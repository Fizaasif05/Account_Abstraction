// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {SimpleAccount} from "./SimpleAccount.sol";
import {IEntryPoint} from "@account-abstraction/contracts/interfaces/IEntryPoint.sol";

/**
 * @title SimpleAccountFactory
 * @notice Deploys SimpleAccount wallets deterministically using CREATE2
 *
 * Why CREATE2?
 *  → Wallet address is predictable BEFORE deployment
 *  → Users can receive funds at their wallet address even before it's deployed
 *  → Bundler puts `initCode` in UserOp → EntryPoint calls factory → wallet deployed + op executed
 */
contract SimpleAccountFactory {
    IEntryPoint public immutable entryPoint;

    event AccountCreated(address indexed account, address indexed owner, uint256 salt);

    constructor(IEntryPoint _entryPoint) {
        entryPoint = _entryPoint;
    }

    /**
     * @notice Deploy a new SimpleAccount for `owner` with a given `salt`
     * @dev    If wallet already exists at that address, returns existing address (idempotent)
     * @param owner   The EOA that will control this wallet
     * @param salt    Arbitrary number — change to deploy multiple wallets for same owner
     * @return account  Address of the deployed (or existing) wallet
     */
    function createAccount(address owner, uint256 salt) external returns (SimpleAccount account) {
        address computed = getAddress(owner, salt);

        // If already deployed, just return it
        if (computed.code.length > 0) {
            return SimpleAccount(payable(computed));
        }

        // Deploy via CREATE2
        account = new SimpleAccount{salt: bytes32(salt)}(entryPoint);
        account.initialize(owner);

        emit AccountCreated(address(account), owner, salt);
    }

    /**
     * @notice Compute the counterfactual address — wallet address BEFORE deployment
     * @param owner  Owner EOA
     * @param salt   Salt used during deployment
     * @return       Predicted wallet address
     */
    function getAddress(address owner, uint256 salt) public view returns (address) {
        bytes memory bytecode = abi.encodePacked(
            type(SimpleAccount).creationCode,
            abi.encode(entryPoint)
        );

        bytes32 bytecodeHash = keccak256(bytecode);

        // Standard CREATE2 address formula
        return address(
            uint160(
                uint256(
                    keccak256(
                        abi.encodePacked(
                            bytes1(0xff),
                            address(this),
                            bytes32(salt),
                            bytecodeHash
                        )
                    )
                )
            )
        );
    }

    /**
     * @notice Build the `initCode` field for a UserOperation
     * @dev    initCode = factory address (20 bytes) + createAccount calldata
     * @param owner  Owner EOA
     * @param salt   Salt
     * @return       Packed initCode bytes
     */
    function getInitCode(address owner, uint256 salt) external view returns (bytes memory) {
        return abi.encodePacked(
            address(this),
            abi.encodeCall(this.createAccount, (owner, salt))
        );
    }
}
