// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {IEntryPoint} from "@account-abstraction/contracts/interfaces/IEntryPoint.sol";
import {BaseAccount} from "@account-abstraction/contracts/core/BaseAccount.sol";
import {PackedUserOperation} from "@account-abstraction/contracts/interfaces/PackedUserOperation.sol";

/**
 * @title SimpleAccount
 * @notice ERC-4337 smart contract wallet — owner controls via UserOps
 *
 * Flow:
 *  User signs UserOperation  →  Bundler sends to EntryPoint
 *  EntryPoint calls validateUserOp()  →  EntryPoint calls execute()
 */
contract SimpleAccount is BaseAccount {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    // ─── State ───────────────────────────────────────────────────────────────
    address public owner;
    IEntryPoint private immutable _entryPoint;

    // ─── Events ──────────────────────────────────────────────────────────────
    event SimpleAccountInitialized(address indexed entryPoint, address indexed owner);
    event Executed(address indexed target, uint256 value, bytes data);

    // ─── Modifiers ───────────────────────────────────────────────────────────
    modifier onlyOwnerOrEntryPoint() {
        require(
            msg.sender == owner || msg.sender == address(_entryPoint),
            "SimpleAccount: not owner or entryPoint"
        );
        _;
    }

    // ─── Constructor ─────────────────────────────────────────────────────────
    constructor(IEntryPoint anEntryPoint) {
        _entryPoint = anEntryPoint;
    }

    // ─── Initializer (called by factory) ─────────────────────────────────────
    function initialize(address anOwner) external {
        require(owner == address(0), "SimpleAccount: already initialized");
        owner = anOwner;
        emit SimpleAccountInitialized(address(_entryPoint), owner);
    }

    // ─── BaseAccount overrides ────────────────────────────────────────────────

    /// @notice Returns the EntryPoint this account trusts
    function entryPoint() public view override returns (IEntryPoint) {
        return _entryPoint;
    }

    /**
     * @notice Validate that the UserOperation was signed by the owner
     * @dev    EntryPoint calls this before execution
     * @return validationData  0 = valid, 1 = invalid (SIG_VALIDATION_FAILED)
     */
    function _validateSignature(
        PackedUserOperation calldata userOp,
        bytes32 userOpHash
    ) internal view override returns (uint256 validationData) {
        bytes32 ethSignedHash = userOpHash.toEthSignedMessageHash();
        address recovered = ethSignedHash.recover(userOp.signature);

        if (recovered != owner) {
    return 1; // SIG_VALIDATION_FAILED
}
return 0; // valid
    }

    // ─── Execution ────────────────────────────────────────────────────────────

    /**
     * @notice Execute a single call — called by EntryPoint after validation
     * @param target  Contract / EOA to call
     * @param value   ETH to send
     * @param data    Calldata
     */
    function execute(
        address target,
        uint256 value,
        bytes calldata data
    ) external override onlyOwnerOrEntryPoint {
        (bool success, bytes memory result) = target.call{value: value}(data);
        if (!success) {
            assembly {
                revert(add(result, 32), mload(result))
            }
        }
        emit Executed(target, value, data);
    }

    /**
     * @notice Execute a batch of calls atomically
     * @param targets  Array of addresses
     * @param values   Array of ETH values
     * @param datas    Array of calldatas
     */
    function executeBatch(
        address[] calldata targets,
        uint256[] calldata values,
        bytes[] calldata datas
    ) external onlyOwnerOrEntryPoint {
        require(
            targets.length == values.length && values.length == datas.length,
            "SimpleAccount: length mismatch"
        );
        for (uint256 i = 0; i < targets.length; i++) {
            (bool success, bytes memory result) = targets[i].call{value: values[i]}(datas[i]);
            if (!success) {
                assembly {
                    revert(add(result, 32), mload(result))
                }
            }
            emit Executed(targets[i], values[i], datas[i]);
        }
    }

    // ─── Deposit helpers ──────────────────────────────────────────────────────

    /// @notice Deposit ETH into EntryPoint for gas prefunding
    function addDeposit() external payable {
        _entryPoint.depositTo{value: msg.value}(address(this));
    }

    /// @notice Check how much ETH is deposited in EntryPoint
    function getDeposit() external view returns (uint256) {
        return _entryPoint.balanceOf(address(this));
    }

    /// @notice Withdraw deposit from EntryPoint
    function withdrawDeposit(address payable to, uint256 amount) external {
        require(msg.sender == owner, "SimpleAccount: not owner");
        _entryPoint.withdrawTo(to, amount);
    }

    // ─── Receive ETH ─────────────────────────────────────────────────────────
    receive() external payable {}
}
