// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title GovernanceExecutor
 * @dev Executes successful proposals relayed from the verification chain.
 */
contract GovernanceExecutor is Ownable {
    address public relayer;
    mapping(bytes32 => bool) public authorizedProposals;

    event ProposalAuthorized(bytes32 indexed actionDataHash);
    event ProposalExecuted(bytes32 indexed actionDataHash);

    constructor(address _relayer) Ownable(msg.sender) {
        relayer = _relayer;
    }

    function authorizeProposal(bytes32 actionDataHash) external {
        require(msg.sender == relayer, "Not authorized relayer");
        authorizedProposals[actionDataHash] = true;
        emit ProposalAuthorized(actionDataHash);
    }

    function execute(address target, uint256 value, bytes calldata data)  external {
        bytes32 actionDataHash = keccak256(abi.encode(target, value, data));
        require(authorizedProposals[actionDataHash], "Proposal not authorized");
        
        delete authorizedProposals[actionDataHash];

        (bool success, ) = target.call{value: value}(data);
        require(success, "Execution failed");
        
        emit ProposalExecuted(actionDataHash);
    }

    function setRelayer(address _newRelayer) external onlyOwner {
        relayer = _newRelayer;
    }

    function isAuthorized(bytes32 actionDataHash) external view returns (bool) {
        return authorizedProposals[actionDataHash];
    }
}