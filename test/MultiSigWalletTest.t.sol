// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";
import {DeployMultiSigWallet} from "../script/DeployMultiSigWallet.s.sol";
import {PaymentReceiver, TreasuryToken} from "./helpers/CallTargets.sol";

contract MultiSigWalletTest is Test {
    MultiSigWallet private wallet;
    uint256 private constant REQUIRED_CONFIRMATIONS = 2;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address charlie = makeAddr("charlie");
    address david = makeAddr("david");

    function setUp() external {
        address[] memory owners = new address[](3);

        owners[0] = alice;
        owners[1] = bob;
        owners[2] = charlie;

        DeployMultiSigWallet deployer = new DeployMultiSigWallet();

        wallet = deployer.run(owners, REQUIRED_CONFIRMATIONS);
    }

    function testWalletInitializesCorrectly() external view {
        address[] memory owners = wallet.getOwner();
        assertEq(owners.length, 3);
        assertEq(owners[0], alice);
        assertEq(owners[1], bob);
        assertEq(owners[2], charlie);

        assertTrue(wallet.isOwner(alice));
        assertTrue(wallet.isOwner(bob));
        assertTrue(wallet.isOwner(charlie));

        assertFalse(wallet.isOwner(david));
        assertEq(wallet.getRequiredConfirmations(), REQUIRED_CONFIRMATIONS);
        assertEq(wallet.getTransactionCount(), 0);
    }

    function testIsOwnerChecksTheRequestedAccount() external {
        vm.prank(david);
        assertTrue(wallet.isOwner(alice));
        vm.prank(alice);
        assertFalse(wallet.isOwner(david));
    }

    function testWalletReceivesETH() external {
        vm.deal(alice, 5 ether);
        vm.prank(alice);
        (bool success,) = address(wallet).call{value: 2 ether}("");

        assertTrue(success);
        assertEq(alice.balance, 3 ether);
        assertEq(address(wallet).balance, 2 ether);
    }

    function testDepositEmitsEvent() external {
        vm.deal(address(wallet), 5 ether);
        vm.deal(david, 2 ether);
        vm.expectEmit(true, false, false, true, address(wallet));
        emit MultiSigWallet.Deposit(david, 2 ether, 7 ether);

        vm.prank(david);
        (bool success,) = address(wallet).call{value: 2 ether}("");

        assertTrue(success);
        assertEq(address(wallet).balance, 7 ether);
    }

    function testUnknownCalldataDoesNotTriggerReceive() external {
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (bool success,) = address(wallet).call{value: 1 ether}(hex"1234");

        assertFalse(success);
        assertEq(alice.balance, 1 ether);
        assertEq(address(wallet).balance, 0);
    }

    function testOwnerCanSubmitTransaction() external {
        vm.deal(address(wallet), 5 ether);

        vm.expectEmit(true, true, true, true, address(wallet));
        emit MultiSigWallet.SubmitTransaction(alice, 0, david, 1 ether, "");

        vm.prank(alice);
        wallet.submitTransaction(david, 1 ether, "");
        assertEq(wallet.getTransactionCount(), 1);

        (address to, uint256 value, bytes memory data, bool executed, uint256 votes) = wallet.s_transactions(0);
        assertEq(to, david);
        assertEq(value, 1 ether);
        assertEq(data.length, 0);
        assertFalse(executed);
        assertEq(votes, 0);
        assertFalse(wallet.s_isConfirmed(0, alice));
        assertEq(address(wallet).balance, 5 ether);
        assertEq(david.balance, 0);
    }

    function testNonOwnerCannotSubmitTransaction() external {
        vm.expectRevert("Not owner");
        vm.prank(david);
        wallet.submitTransaction(david, 1 ether, "");
        assertEq(wallet.getTransactionCount(), 0);
    }

    function testSecondTransactionHasItsOwnIndexAndData() external {
        _submitPayment();
        bytes memory payload = abi.encodeCall(PaymentReceiver.record, (42));
        PaymentReceiver receiver = new PaymentReceiver();

        vm.expectEmit(true, true, true, true, address(wallet));
        emit MultiSigWallet.SubmitTransaction(bob, 1, address(receiver), 0, payload);
        vm.prank(bob);
        wallet.submitTransaction(address(receiver), 0, payload);

        (address first,,,,) = wallet.s_transactions(0);
        (address second,, bytes memory data,,) = wallet.s_transactions(1);
        assertEq(first, david);
        assertEq(second, address(receiver));
        assertEq(data, payload);
        assertEq(wallet.getTransactionCount(), 2);
    }

    function testConfirmationUpdatesOnlyTheSigningOwner() external {
        _submitPayment();
        vm.expectEmit(true, true, false, false, address(wallet));
        emit MultiSigWallet.ConfirmTransaction(alice, 0);
        _confirm(alice, 0);

        assertTrue(wallet.s_isConfirmed(0, alice));
        assertFalse(wallet.s_isConfirmed(0, bob));
        _assertState(0, 1, false);
    }

    function testOwnerCannotConfirmTwice() external {
        _submitPayment();
        _confirm(alice, 0);

        vm.expectRevert("Already confirmed");
        _confirm(alice, 0);
        _assertState(0, 1, false);
    }

    function testNonOwnerCannotConfirm() external {
        _submitPayment();
        vm.expectRevert("Not owner");
        _confirm(david, 0);
        _assertState(0, 0, false);
    }

    function testRevokeLeavesOtherOwnersVotesIntact() external {
        _submitPayment();
        _approveFirstTransaction();
        vm.expectEmit(true, true, false, false, address(wallet));
        emit MultiSigWallet.RevokeConfirmation(alice, 0);
        vm.prank(alice);
        wallet.revokeConfirmation(0);

        assertFalse(wallet.s_isConfirmed(0, alice));
        assertTrue(wallet.s_isConfirmed(0, bob));
        _assertState(0, 1, false);
    }

    function testOwnerCannotRevokeAnotherOwnersVote() external {
        _submitPayment();
        _confirm(alice, 0);
        vm.expectRevert("Not yet confirmed");
        vm.prank(bob);
        wallet.revokeConfirmation(0);
        _assertState(0, 1, false);
    }

    function testNonOwnerCannotRevoke() external {
        _submitPayment();
        vm.expectRevert("Not owner");
        vm.prank(david);
        wallet.revokeConfirmation(0);
    }

    function testCannotRevokeTwiceButCanConfirmAgain() external {
        _submitPayment();
        _confirm(alice, 0);
        vm.prank(alice);
        wallet.revokeConfirmation(0);
        _assertState(0, 0, false);

        vm.expectRevert("Not yet confirmed");
        vm.prank(alice);
        wallet.revokeConfirmation(0);

        _confirm(alice, 0);
        _assertState(0, 1, false);
    }

    function testVotesAreIndependentAcrossTransactions() external {
        _submitPayment();
        _submitPayment();
        _approveFirstTransaction();
        _confirm(alice, 1);
        vm.prank(alice);
        wallet.revokeConfirmation(1);

        _assertState(0, 2, false);
        _assertState(1, 0, false);
        assertTrue(wallet.s_isConfirmed(0, alice));
        assertFalse(wallet.s_isConfirmed(1, alice));
    }

    function testEmptyWalletHasNoTransactionZero() external {
        _expectInvalidIndex(0);
    }

    function testIndexEqualToLengthIsInvalid() external {
        _submitPayment();
        _expectInvalidIndex(1);
    }

    function testDepositApproveAndExecuteOnce() external {
        vm.deal(bob, 5 ether);
        vm.prank(bob);
        (bool deposited,) = address(wallet).call{value: 5 ether}("");
        assertTrue(deposited);
        _submitPayment();
        _approveFirstTransaction();
        _assertState(0, 2, false);
        assertEq(david.balance, 0);

        // Charlie can execute once Alice and Bob have approved.
        vm.expectEmit(true, true, false, false, address(wallet));
        emit MultiSigWallet.ExecuteTransaction(charlie, 0);
        vm.prank(charlie);
        wallet.executeTransaction(0);

        vm.expectRevert("Already executed");
        vm.prank(alice);
        wallet.executeTransaction(0);
        _assertState(0, 2, true);
        assertEq(wallet.getTransactionCount(), 1);
        assertEq(address(wallet).balance, 4 ether);
        assertEq(david.balance, 1 ether);
    }

    function testNonOwnerCannotExecuteApprovedPayment() external {
        vm.deal(address(wallet), 1 ether);
        _submitPayment();
        _approveFirstTransaction();
        vm.expectRevert("Not owner");
        vm.prank(david);
        wallet.executeTransaction(0);
        _assertState(0, 2, false);
    }

    function testCannotExecuteWithoutConfirmations() external {
        vm.deal(address(wallet), 1 ether);
        _submitPayment();
        vm.expectRevert("Not enough confirmation");
        vm.prank(alice);
        wallet.executeTransaction(0);
    }

    function testRevocationBlocksExecutionUntilThresholdIsRestored() external {
        vm.deal(address(wallet), 1 ether);
        _submitPayment();
        _approveFirstTransaction();
        vm.prank(alice);
        wallet.revokeConfirmation(0);

        vm.expectRevert("Not enough confirmation");
        vm.prank(bob);
        wallet.executeTransaction(0);
        _assertState(0, 1, false);
        assertEq(david.balance, 0);

        _confirm(charlie, 0);
        vm.prank(bob);
        wallet.executeTransaction(0);
        assertEq(david.balance, 1 ether);
    }

    function testMoreConfirmationsThanRequiredCanExecute() external {
        vm.deal(address(wallet), 1 ether);
        _submitPayment();
        _approveFirstTransaction();
        _confirm(charlie, 0);
        vm.prank(bob);
        wallet.executeTransaction(0);
        _assertState(0, 3, true);
        assertEq(david.balance, 1 ether);
    }

    function testCannotChangeVotesAfterExecution() external {
        vm.deal(address(wallet), 1 ether);
        _submitPayment();
        _approveFirstTransaction();
        vm.prank(bob);
        wallet.executeTransaction(0);

        vm.expectRevert("Already executed");
        _confirm(charlie, 0);
        vm.expectRevert("Already executed");
        vm.prank(alice);
        wallet.revokeConfirmation(0);
        _assertState(0, 2, true);
    }

    function testUnderfundedPaymentCanBeRetriedAfterDeposit() external {
        _submitPayment();
        _approveFirstTransaction();
        vm.expectRevert("Transaction failed");
        vm.prank(alice);
        wallet.executeTransaction(0);
        _assertState(0, 2, false);
        assertEq(david.balance, 0);

        vm.deal(alice, 1 ether);
        vm.startPrank(alice);
        (bool sent,) = address(wallet).call{value: 1 ether}("");
        assertTrue(sent);
        wallet.executeTransaction(0);
        vm.stopPrank();
        _assertState(0, 2, true);
        assertEq(david.balance, 1 ether);
    }

    function testRejectedPaymentRollsBackExecution() external {
        PaymentReceiver receiver = new PaymentReceiver();
        vm.deal(address(wallet), 1 ether);
        vm.prank(alice);
        wallet.submitTransaction(address(receiver), 1 ether, "");
        _approveFirstTransaction();

        vm.expectRevert("Transaction failed");
        vm.prank(alice);
        wallet.executeTransaction(0);
        _assertState(0, 2, false);
        assertEq(address(wallet).balance, 1 ether);
        assertEq(address(receiver).balance, 0);
    }

    function testForwardsCalldataAndEtherFromWallet() external {
        PaymentReceiver receiver = new PaymentReceiver();
        vm.deal(address(wallet), 3 ether);
        vm.prank(alice);
        wallet.submitTransaction(address(receiver), 1 ether, abi.encodeCall(PaymentReceiver.record, (42)));
        _approveFirstTransaction();
        vm.prank(charlie);
        wallet.executeTransaction(0);

        assertEq(receiver.caller(), address(wallet));
        assertEq(receiver.number(), 42);
        assertEq(address(receiver).balance, 1 ether);
        assertEq(address(wallet).balance, 2 ether);
    }

    function testApprovedERC20TransferSpendsTokensFromTreasury() external {
        TreasuryToken token = new TreasuryToken(address(wallet));
        uint256 amount = 100 * 10 ** token.decimals();
        uint256 initialBalance = token.balanceOf(address(wallet));
        vm.prank(bob);
        wallet.submitTransaction(address(token), 0, abi.encodeCall(token.transfer, (david, amount)));
        _approveFirstTransaction();
        assertEq(token.balanceOf(david), 0);

        vm.prank(charlie);
        wallet.executeTransaction(0);
        assertEq(token.balanceOf(address(wallet)), initialBalance - amount);
        assertEq(token.balanceOf(david), amount);
        _assertState(0, 2, true);
    }

    function testFuzzPaymentTransfersOnlyApprovedAmount(uint96 amount, uint96 remainder) external {
        vm.deal(address(wallet), uint256(amount) + remainder);
        vm.prank(alice);
        wallet.submitTransaction(david, amount, "");
        _approveFirstTransaction();
        vm.prank(bob);
        wallet.executeTransaction(0);

        assertEq(david.balance, amount);
        assertEq(address(wallet).balance, remainder);
    }

    function testFuzzVoteCountMatchesOwnerFlags(uint8[8] calldata actions) external {
        _submitPayment();
        address[] memory owners = wallet.getOwner();
        for (uint256 i = 0; i < actions.length; i++) {
            address owner = owners[actions[i] % owners.length];
            if (wallet.s_isConfirmed(0, owner)) {
                vm.prank(owner);
                wallet.revokeConfirmation(0);
            } else {
                _confirm(owner, 0);
            }

            uint256 count;
            for (uint256 j = 0; j < owners.length; j++) {
                if (wallet.s_isConfirmed(0, owners[j])) count++;
            }
            _assertState(0, count, false);
        }
    }

    function _submitPayment() private {
        vm.prank(alice);
        wallet.submitTransaction(david, 1 ether, "");
    }

    function _confirm(address owner, uint256 index) private {
        vm.prank(owner);
        wallet.confirmTransaction(index);
    }

    function _approveFirstTransaction() private {
        _confirm(alice, 0);
        _confirm(bob, 0);
    }

    function _assertState(uint256 index, uint256 expectedVotes, bool expectedExecuted) private view {
        (,,, bool executed, uint256 votes) = wallet.s_transactions(index);
        assertEq(votes, expectedVotes);
        assertEq(executed, expectedExecuted);
    }

    function _expectInvalidIndex(uint256 index) private {
        vm.startPrank(alice);
        vm.expectRevert(bytes(""));
        wallet.confirmTransaction(index);
        vm.expectRevert(bytes(""));
        wallet.revokeConfirmation(index);
        vm.expectRevert(bytes(""));
        wallet.executeTransaction(index);
        vm.stopPrank();
    }
}
