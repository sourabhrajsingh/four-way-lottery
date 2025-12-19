// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "forge-std/Script.sol";
import {FourWayLotteryConsumer} from "../src/Lottery.sol";

contract DeployFourWayLottery is Script {
    function setUp() public {}

    function run() public {
        // Load private key from environment (recommended: use --private-key or forged env var)
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        // Start broadcasting transactions
        vm.startBroadcast(deployerPrivateKey);

        // Deploy the contract
        FourWayLotteryConsumer lottery = new FourWayLotteryConsumer();

        // Log the deployed address
        console.log("FourWayLotteryConsumer deployed at:", address(lottery));

        // Optional: Log default entry fee
        console.log("Default entry fee:", lottery.entryFee(), "wei");

        vm.stopBroadcast();
    }
}
