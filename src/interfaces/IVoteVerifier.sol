// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
/**
 * @title VoteVerifier
 * @dev Verifies and tallies off-chain EIP-712 votes on a low-cost chain.
 */

interface IVoteVerifier {
    struct Vote {
        uint256 proposalId;
        address voter;
        uint256 power;
        bool support;
        uint256 nonce;
        uint256 deadline;
    }

    struct Proposal {
        uint256 snapshotBlock;
        uint256 snapshotExchangeRate;
        bytes32 powerMerkleRoot;
        bytes32 actionDataHash;
        uint256 endTime;
    }


    event ProposalInitialized(uint256 indexed proposalId, bytes32 powerMerkleRoot, bytes32 actionDataHash, uint256 endTime);
    event VoteCast(uint256 indexed proposalId, address indexed voter, uint256 power, bool support);
    event ProposalPassed(uint256 indexed proposalId, bytes32 actionDataHash);

    function initializeProposal(
        uint256 proposalId,
        bytes32 powerMerkleRoot,
        bytes32 actionDataHash,
        uint256 quorum,
        uint256 threshold,
        uint256 endTime
    ) external;

    function castVoteBySig(
        Vote calldata vote,
        bytes32[] calldata proof,
        bytes calldata signature
    ) external;
}