//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IGovernanceExecutor {
    // Events
    event ProposalAuthorized(bytes32 indexed actionDataHash);
    event ProposalExecuted(bytes32 indexed actionDataHash);
    event ProposalCreated(
        uint256 indexed proposalId,
        bytes32 powerMerkleRoot,
        bytes32 indexed actionDataHash,
        uint256 snapshotBlock,
        uint256 snapshotExchangeRate,
        uint256 endTime
    );
    // Functions
    function authorizeProposal(bytes32 actionDataHash) external;
    function execute(address target, uint256 value, bytes calldata data) external payable;
}