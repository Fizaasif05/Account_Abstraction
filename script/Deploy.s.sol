// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {SimpleAccount} from "../src/SimpleAccount.sol";
import {SimpleAccountFactory} from "../src/SimpleAccountFactory.sol";
import {IEntryPoint} from "@account-abstraction/contracts/interfaces/IEntryPoint.sol";

/**
 * @title Deploy
 * @notice Deploys SimpleAccountFactory + creates a SimpleAccount wallet
 *
 * Usage:
 *   forge script script/Deploy.s.sol \
 *     --rpc-url $SEPOLIA_RPC_URL \
 *     --broadcast \
 *     --private-key $PRIVATE_KEY \
 *     -vvvv
 *
 * Env vars needed in .env:
 *   PRIVATE_KEY=0x...
 *   SEPOLIA_RPC_URL=https://...
 *   ENTRY_POINT=0x0000000071727De22E5E9d8BAf0edAc6f37da032   (ERC-4337 v0.7 EntryPoint)
 */
contract Deploy is Script {
    // ERC-4337 v0.7 EntryPoint — same address on all EVM chains
    address constant ENTRY_POINT_V07 = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        // Optional: override EntryPoint via env
        address entryPointAddr = vm.envOr("ENTRY_POINT", ENTRY_POINT_V07);

        console.log("=== Account Abstraction Deploy ===");
        console.log("Deployer      :", deployer);
        console.log("EntryPoint    :", entryPointAddr);

        vm.startBroadcast(deployerKey);

        // 1. Deploy Factory
        SimpleAccountFactory factory = new SimpleAccountFactory(
            IEntryPoint(entryPointAddr)
        );
        console.log("Factory       :", address(factory));

        // 2. Predict wallet address (counterfactual — before deployment)
        uint256 salt = 0;
        address predicted = factory.getAddress(deployer, salt);
        console.log("Wallet (pred) :", predicted);

        // 3. Deploy the wallet
        SimpleAccount wallet = factory.createAccount(deployer, salt);
        console.log("Wallet (real) :", address(wallet));
        console.log("Owner         :", wallet.owner());

        // 4. Log initCode (needed for first-time UserOp)
        bytes memory initCode = factory.getInitCode(deployer, salt);
        console.log("initCode len  :", initCode.length);

        vm.stopBroadcast();

        console.log("\n--- Next Steps ---");
        console.log("1. Fund wallet with ETH for gas:");
        console.log("   cast send", address(wallet), "--value 0.01ether --private-key $PRIVATE_KEY");
        console.log("2. Or deposit into EntryPoint:");
        console.log("   cast send", address(wallet), '"addDeposit()" --value 0.01ether');
    }
}
