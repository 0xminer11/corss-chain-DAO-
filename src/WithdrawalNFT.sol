// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title WithdrawalNFT
 * @dev An ERC721 token representing a pending withdrawal from the vault.
 * Each NFT is a unique claim on a specific amount of assets that become available after an unbonding period.
 * The vault is the only authorized minter/burner.
 */
contract WithdrawalNFT is ERC721, Ownable {
    uint256 private _nextTokenId;

    constructor(string memory name, string memory symbol)
        ERC721(name, symbol)
        Ownable(msg.sender)
    {}

    /**
     * @dev Safely mints a new WithdrawalNFT and assigns it to an owner.
     * Can only be called by the owner (the vault contract).
     * @return The ID of the newly minted token.
     */
    function safeMint(address to) external onlyOwner returns (uint256) {
        uint256 tokenId = _nextTokenId++;
        _safeMint(to, tokenId);
        return tokenId;
    }
    
    /**
     * @dev Burns a specific NFT.
     * Can only be called by the owner (the vault contract).
     */
    function burn(uint256 tokenId) external onlyOwner {
        _burn(tokenId);
    }
}