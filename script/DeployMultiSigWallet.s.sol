//SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Script} from "forge-std/Script.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";

contract DeployMultiSigWallet is Script {
    function run(address[] memory owners, uint256 requiredConfirmations) external returns (MultiSigWallet wallet) {
        vm.startBroadcast();
        wallet = new MultiSigWallet(owners, requiredConfirmations);
        vm.stopBroadcast();
    }
}
