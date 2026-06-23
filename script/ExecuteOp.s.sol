// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {SimpleAccount} from "../src/SimpleAccount.sol";
import {IEntryPoint} from "@account-abstraction/contracts/interfaces/IEntryPoint.sol";
import {PackedUserOperation} from "@account-abstraction/contracts/interfaces/PackedUserOperation.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract ExecuteOp is Script {
    using MessageHashUtils for bytes32;

    address constant ENTRY_POINT_V07 = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;

    function run() external {
        uint256 ownerKey    = vm.envUint("PRIVATE_KEY");
        address owner       = vm.addr(ownerKey);
        address walletAddr  = vm.envAddress("WALLET_ADDRESS");
        address targetAddr  = vm.envAddress("TARGET_ADDRESS");
        address entryPtAddr = vm.envOr("ENTRY_POINT", ENTRY_POINT_V07);

        IEntryPoint entryPoint = IEntryPoint(entryPtAddr);

        console.log("=== Sending UserOperation ===");
        console.log("Owner   :", owner);
        console.log("Wallet  :", walletAddr);
        console.log("Target  :", targetAddr);

        // 1. callData — wallet.execute(target, 0, "")
        bytes memory callData = abi.encodeCall(
            SimpleAccount.execute,
            (targetAddr, 0, "")
        );

        // 2. Gas limits — generous values to avoid prefund issues
        bytes32 accountGasLimits = bytes32(
            (uint256(200_000) << 128) | uint256(200_000)
        );

        // 3. Gas fees — basefee + good buffer
        uint256 maxPriority = 2 gwei;
        uint256 maxFee      = block.basefee + 3 gwei;
        bytes32 gasFees = bytes32(
            (uint256(maxPriority) << 128) | uint256(maxFee)
        );

        // 4. Nonce
        uint256 nonce = entryPoint.getNonce(walletAddr, 0);
        console.log("Nonce     :", nonce);

        // 5. Build UserOp (signature empty for now)
        PackedUserOperation memory userOp = PackedUserOperation({
            sender:             walletAddr,
            nonce:              nonce,
            initCode:           "",
            callData:           callData,
            accountGasLimits:   accountGasLimits,
            preVerificationGas: 100_000,
            gasFees:            gasFees,
            paymasterAndData:   "",
            signature:          ""
        });

        // 6. Hash → eth prefix → sign
        bytes32 userOpHash = entryPoint.getUserOpHash(userOp);
        bytes32 ethHash    = userOpHash.toEthSignedMessageHash();

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerKey, ethHash);
        userOp.signature = abi.encodePacked(r, s, v);

        console.log("UserOpHash:", vm.toString(userOpHash));

        // 7. Submit
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = userOp;

        vm.startBroadcast(ownerKey);
        entryPoint.handleOps{gas: 600_000}(ops, payable(owner));
        vm.stopBroadcast();

        console.log("UserOperation executed successfully!");
    }
}
