// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract PaymentReceiver {
    address public caller;
    uint256 public number;

    receive() external payable {
        revert("Use record");
    }

    function record(uint256 value) external payable {
        caller = msg.sender;
        number = value;
    }
}

contract TreasuryToken is ERC20 {
    constructor(address treasury) ERC20("Treasury Test Token", "TTT") {
        _mint(treasury, 1_000 * 10 ** decimals());
    }
}
