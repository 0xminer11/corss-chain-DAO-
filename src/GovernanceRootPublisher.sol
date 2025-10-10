// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import { IStakingVault } from "./interfaces/IStakingVault.sol";
/**
 * @title GovernanceRootPublisher
 * @dev Creates governance proposals by snapshotting key data on-chain.
 */
contract GovernanceRootPublisher is Ownable {
    struct Proposal {
        uint256 snapshotBlock;
        uint256 snapshotExchangeRate;
        bytes32 powerMerkleRoot;
        bytes32 actionDataHash;
        uint256 endTime;
    }

    IStakingVault public immutable vault;
    uint256 public proposalCounter;
    mapping(uint256 => Proposal) public proposals;

    event ProposalCreated(
        uint256 indexed proposalId,
        bytes32 powerMerkleRoot,
        bytes32 indexed actionDataHash,
        uint256 snapshotBlock,
        uint256 snapshotExchangeRate,
        uint256 endTime
    );

    constructor(address _vaultAddress) Ownable(msg.sender) {
        vault = IStakingVault(_vaultAddress);
    }

    function propose(
        bytes32 powerMerkleRoot,
        bytes32 actionDataHash,
        uint256 duration
    ) external onlyOwner returns (uint256) {
        require(duration > 0, "Duration must be positive");
        uint256 proposalId = ++proposalCounter;

        proposals[proposalId] = Proposal({
            snapshotBlock: block.number - 1, // Use previous block for consistency
            snapshotExchangeRate: vault.exchangeRate(),
            powerMerkleRoot: powerMerkleRoot,
            actionDataHash: actionDataHash,
            endTime: block.timestamp + duration
        });

        emit ProposalCreated(
            proposalId,
            powerMerkleRoot,
            actionDataHash,
            block.number - 1,
            vault.exchangeRate(),
            block.timestamp + duration
        );
        return proposalId;
    }

    function getProposal(uint256 proposalId) external view returns (Proposal memory) {
        return proposals[proposalId];
    }

    function getLatestProposalId() external view returns (uint256) {
        return proposalCounter;
    }
}
