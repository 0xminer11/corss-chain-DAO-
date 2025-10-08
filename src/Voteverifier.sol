// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";
// import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

/**
 * @title VoteVerifier
 * @dev Verifies EIP-712 votes and Merkle proofs on a low-cost chain.
 */
contract VoteVerifier is EIP712, Ownable {
    struct ProposalInfo {
        bytes32 powerMerkleRoot;
        bytes32 actionDataHash;
        uint256 endTime;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 quorum; // Minimum total voting power required
        uint256 threshold; // Percentage of `for` votes required to pass
    }

    struct Vote {
        address voter;
        uint256 proposalId;
        uint256 power;
        bool support; // true for 'for', false for 'against'
        uint256 nonce;
        uint256 deadline;
    }

    mapping(uint256 => ProposalInfo) public proposalInfo;
    mapping(uint256 => mapping(address => bool)) public hasVoted;
    mapping(address => uint256) public nonces;

    bytes32 private constant VOTE_TYPEHASH = keccak256(
        "Vote(address voter,uint256 proposalId,uint256 power,bool support,uint256 nonce,uint256 deadline)"
    );

    event ProposalPassed(uint256 indexed proposalId, bytes32 indexed actionDataHash);
    event VoteCast(uint256 indexed proposalId, address indexed voter, uint256 power, bool support);

    constructor(string memory name, string memory version) EIP712(name, version) Ownable(msg.sender) {}

    /**
     * @notice Initializes a proposal, making it ready for voting.
     * Can only be called by the owner (a trusted relayer).
     */
    function initializeProposal(
        uint256 proposalId,
        bytes32 powerMerkleRoot,
        bytes32 actionDataHash,
        uint256 endTime,
        uint256 quorum,
        uint256 threshold
    ) external onlyOwner {
        require(proposalInfo[proposalId].endTime == 0, "Proposal already exists");
        require(threshold > 50 && threshold <= 100, "Invalid threshold");

        proposalInfo[proposalId] = ProposalInfo({
            powerMerkleRoot: powerMerkleRoot,
            actionDataHash: actionDataHash,
            endTime: endTime,
            forVotes: 0,
            againstVotes: 0,
            quorum: quorum,
            threshold: threshold
        });
    }

    /**
     * @notice Casts a vote using a signed EIP-712 message.
     */
    function castVoteBySig(
        Vote calldata vote,
        bytes32[] calldata proof,
        bytes calldata signature
    ) external {
        ProposalInfo storage p = proposalInfo[vote.proposalId];
        require(block.timestamp <= p.endTime, "Voting has ended");
        require(block.timestamp <= vote.deadline, "Signature expired");
        require(!hasVoted[vote.proposalId][vote.voter], "Already voted");

        // 1. Verify Merkle Proof
        bytes32 leaf = keccak256(abi.encodePacked(vote.voter, vote.power));
        require(
            MerkleProof.verify(proof, p.powerMerkleRoot, leaf),
            "Invalid Merkle proof"
        );

        // 2. Verify EIP-712 Signature
        bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(
            VOTE_TYPEHASH,
            vote.voter,
            vote.proposalId,
            vote.power,
            vote.support,
            vote.nonce,
            vote.deadline
        )));
        address signer = ECDSA.recover(digest, signature);
        require(signer == vote.voter && signer != address(0), "Invalid signature");
        require(nonces[vote.voter] == vote.nonce, "Invalid nonce");

        nonces[vote.voter]++;
        hasVoted[vote.proposalId][vote.voter] = true;

        if (vote.support) {
            p.forVotes += vote.power;
        } else {
            p.againstVotes += vote.power;
        }
        
        emit VoteCast(vote.proposalId, vote.voter, vote.power, vote.support);

        // 3. Check for proposal success
        uint256 totalVotes = p.forVotes + p.againstVotes;
        if (totalVotes >= p.quorum) {
            if ((p.forVotes * 100) / totalVotes > p.threshold) {
                emit ProposalPassed(vote.proposalId, p.actionDataHash);
            }
        }
    }
}
