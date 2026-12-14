//SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

contract MultiSigWallet {
    address[] private s_owners;
    mapping(address => bool) private s_isOwners;
    mapping(uint256 => mapping(address => bool)) public s_isConfirmed;

    uint256 private immutable i_requiredConfirmations;

    struct Transaction {
        address to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 numConfirmations;
    }

    Transaction[] public s_transactions;

    event SubmitTransaction(
        address indexed owner, uint256 indexed txIndex, address indexed to, uint256 value, bytes data
    );

    event ConfirmTransaction(address indexed owner, uint256 indexed txIndex);

    event RevokeConfirmation(address indexed owner, uint256 indexed txIndex);

    event ExecuteTransaction(address indexed owner, uint256 indexed txIndex);

    event Deposit(address indexed sender, uint256 amount, uint256 balance);

    modifier onlyOwner() {
        require(s_isOwners[msg.sender], "Not owner");
        _;
    }

    modifier txExists(uint256 txIndex) {
        require(txIndex < s_transactions.length);
        _;
    }

    constructor(address[] memory owners, uint256 requiredConfirmations) {
        require(owners.length > 0, "Owners required");
        require(requiredConfirmations > 0 && requiredConfirmations <= owners.length, "Invalid required confirmations");

        for (uint256 i = 0; i < owners.length; i++) {
            address owner = owners[i];

            require(owner != address(0), "Invalid owner");
            require(!s_isOwners[owner], "Duplicate owner");

            s_isOwners[owner] = true;
            s_owners.push(owner);
        }

        i_requiredConfirmations = requiredConfirmations;
    }

    receive() external payable {
        emit Deposit(msg.sender, msg.value, uint256(address(this).balance));
    }

    function submitTransaction(address to, uint256 value, bytes calldata data) external onlyOwner {
        uint256 txIndex = s_transactions.length;

        s_transactions.push(Transaction({to: to, value: value, data: data, executed: false, numConfirmations: 0}));

        emit SubmitTransaction(msg.sender, txIndex, to, value, data);
    }

    function confirmTransaction(uint256 txIndex) external onlyOwner txExists(txIndex) {
        require(!s_transactions[txIndex].executed, "Already executed");
        require(!s_isConfirmed[txIndex][msg.sender], "Already confirmed");

        s_isConfirmed[txIndex][msg.sender] = true;
        s_transactions[txIndex].numConfirmations += 1;

        emit ConfirmTransaction(msg.sender, txIndex);
    }

    function revokeConfirmation(uint256 txIndex) external onlyOwner txExists(txIndex) {
        require(!s_transactions[txIndex].executed, "Already executed");
        require(s_isConfirmed[txIndex][msg.sender], "Not yet confirmed");

        s_isConfirmed[txIndex][msg.sender] = false;
        s_transactions[txIndex].numConfirmations -= 1;

        emit RevokeConfirmation(msg.sender, txIndex);
    }

    function executeTransaction(uint256 txIndex) external onlyOwner txExists(txIndex) {
        Transaction storage transaction = s_transactions[txIndex];

        require(!transaction.executed, "Already executed");
        require(transaction.numConfirmations >= i_requiredConfirmations, "Not enough confirmation");

        transaction.executed = true;

        (bool success,) = transaction.to.call{value: transaction.value}(transaction.data);

        require(success, "Transaction failed");

        emit ExecuteTransaction(msg.sender, txIndex);
    }

    function isOwner(address account) external view returns (bool) {
        return s_isOwners[account];
    }

    function getOwner() external view returns (address[] memory) {
        return s_owners;
    }

    function getRequiredConfirmations() external view returns (uint256) {
        return i_requiredConfirmations;
    }

    function getTransactionCount() external view returns (uint256) {
        return s_transactions.length;
    }
}
