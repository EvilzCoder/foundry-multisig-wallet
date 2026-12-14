// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";
import {DeployMultiSigWallet} from "../script/DeployMultiSigWallet.s.sol";

contract WalletDeploymentTest is Test {
    DeployMultiSigWallet private deployer;
    address[] private owners;

    function setUp() external {
        deployer = new DeployMultiSigWallet();
        owners.push(makeAddr("alice"));
        owners.push(makeAddr("bob"));
        owners.push(makeAddr("charlie"));
    }

    function testRejectsEmptyOwnerList() external {
        address[] memory empty = new address[](0);
        vm.expectRevert("Owners required");
        deployer.run(empty, 1);
    }

    function testRejectsZeroAddress() external {
        owners[1] = address(0);
        vm.expectRevert("Invalid owner");
        deployer.run(owners, 2);
    }

    function testRejectsNonAdjacentDuplicateOwners() external {
        owners[2] = owners[0];
        vm.expectRevert("Duplicate owner");
        deployer.run(owners, 2);
    }

    function testRejectsZeroConfirmations() external {
        vm.expectRevert("Invalid required confirmations");
        deployer.run(owners, 0);
    }

    function testRejectsThresholdAboveOwnerCount() external {
        vm.expectRevert("Invalid required confirmations");
        deployer.run(owners, owners.length + 1);
    }

    function testAcceptsOneOfOne() external {
        address[] memory single = new address[](1);
        single[0] = owners[0];
        MultiSigWallet wallet = deployer.run(single, 1);

        assertEq(wallet.getOwner(), single);
        assertEq(wallet.getRequiredConfirmations(), 1);
        assertFalse(wallet.isOwner(address(deployer)));
    }

    function testUnanimousWalletRequiresEveryOwner() external {
        MultiSigWallet wallet = deployer.run(owners, owners.length);
        assertEq(wallet.getRequiredConfirmations(), 3);
        address recipient = makeAddr("recipient");
        vm.deal(address(wallet), 1 ether);
        vm.prank(owners[0]);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(owners[0]);
        wallet.confirmTransaction(0);
        vm.prank(owners[1]);
        wallet.confirmTransaction(0);
        vm.expectRevert("Not enough confirmation");
        vm.prank(owners[0]);
        wallet.executeTransaction(0);

        vm.prank(owners[2]);
        wallet.confirmTransaction(0);
        vm.prank(owners[0]);
        wallet.executeTransaction(0);
        assertEq(recipient.balance, 1 ether);
    }
}
