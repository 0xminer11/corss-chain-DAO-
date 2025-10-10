// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "./interfaces/IVoteVerifier.sol";


/**
 * @title VoteVerifier
 * @dev Verifies and tallies off-chain EIP-712 votes on a low-cost chain.
 */
contract VoteVerifier is IVoteVerifier, EIP712, Ownable {
    struct ProposalInfo {
        bytes32 powerMerkleRoot;
        bytes32 actionDataHash;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 quorum;
        uint256 threshold;
        uint256 endTime;
        bool passed;
    }

    mapping(uint256 => ProposalInfo) public proposalInfo;
    mapping(uint256 => mapping(address => bool)) public hasVoted;
    mapping(address => uint256) public nonces;

    bytes32 private constant VOTE_TYPEHASH = keccak256(
        "Vote(uint256 proposalId,address voter,uint256 power,bool support,uint256 nonce,uint256 deadline)"
    );

    constructor() EIP712("VoteVerifier", "1") Ownable(msg.sender) {}

    function initializeProposal(
        uint256 proposalId,
        bytes32 powerMerkleRoot,
        bytes32 actionDataHash,
        uint256 quorum,
        uint256 threshold,
        uint256 endTime // ADDED
    ) external override onlyOwner {
        require(proposalInfo[proposalId].powerMerkleRoot == bytes32(0), "Proposal already initialized");
        proposalInfo[proposalId] = ProposalInfo({
            powerMerkleRoot: powerMerkleRoot,
            actionDataHash: actionDataHash,
            forVotes: 0,
            againstVotes: 0,
            quorum: quorum,
            threshold: threshold,
            endTime: endTime, // ADDED
            passed: false
        });
        emit ProposalInitialized(proposalId, powerMerkleRoot, actionDataHash, endTime);
    }

    function castVoteBySig(
        Vote calldata vote,
        bytes32[] calldata proof,
        bytes calldata signature
    ) external override {
        ProposalInfo storage p = proposalInfo[vote.proposalId];
        require(p.powerMerkleRoot != bytes32(0), "Proposal not initialized");
        require(block.timestamp < p.endTime, "Voting has ended");
        require(!hasVoted[vote.proposalId][vote.voter], "Already voted");
        require(vote.nonce == nonces[vote.voter], "Invalid nonce");
        require(block.timestamp <= vote.deadline, "Deadline expired");

        bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(
            VOTE_TYPEHASH,
            vote.proposalId,
            vote.voter,
            vote.power,
            vote.support,
            vote.nonce,
            vote.deadline
        )));

        address signer = ECDSA.recover(digest, signature);
        require(signer == vote.voter && signer != address(0), "Invalid signature");

        bytes32 leaf = keccak256(abi.encodePacked(vote.voter, vote.power));
        require(MerkleProof.verify(proof, p.powerMerkleRoot, leaf), "Invalid Merkle proof");

        nonces[vote.voter]++;
        hasVoted[vote.proposalId][vote.voter] = true;

        if (vote.support) {
            p.forVotes += vote.power;
        } else {
            p.againstVotes += vote.power;
        }

        emit VoteCast(vote.proposalId, vote.voter, vote.power, vote.support);

        _checkProposalState(vote.proposalId);
    }

    function _checkProposalState(uint256 proposalId) internal {
        ProposalInfo storage p = proposalInfo[proposalId];
        if (p.passed) return;

        uint256 totalVotes = p.forVotes + p.againstVotes;
        if (totalVotes >= p.quorum && (p.forVotes * 1e18) / totalVotes >= p.threshold) {
            p.passed = true;
            emit ProposalPassed(proposalId, p.actionDataHash);
        }
    }


    function getLeafHash(address voter, uint256 power) external pure returns (bytes32) {
        return keccak256(abi.encodePacked(voter, power));
    }
}