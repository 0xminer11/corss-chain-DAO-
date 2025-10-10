//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IGovernanceRootPublisher {
    
    struct Proposal {
        uint256 snapshotBlock;
        uint256 snapshotExchangeRate;
        bytes32 powerMerkleRoot;
        bytes32 actionDataHash;
        uint256 endTime;
    }

    event ProposalCreated(
        uint256 indexed proposalId,
        bytes32 powerMerkleRoot,
        bytes32 indexed actionDataHash,
        uint256 snapshotBlock,
        uint256 snapshotExchangeRate,
        uint256 endTime
    );

    function proposalCounter() external view returns (uint256);

    function proposals(uint256 proposalId) external view returns (Proposal memory);

    function propose(
        bytes32 powerMerkleRoot,
        bytes32 actionDataHash,
        uint256 duration
    ) external returns (uint256);
}
