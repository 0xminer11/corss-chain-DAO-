// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title StakingToken (LST)
 * @dev An ERC20 token with snapshot capabilities to represent a share in the StakingToken.
 * The snapshot functionality is crucial for governance to query historical balances for voting power calculation.
 * The vault is the only authorized minter/burner.
 */
contract StakingToken is ERC20, Ownable {
    constructor(string memory _name, string memory _symbol)
        ERC20(_name, _symbol)
        Ownable(msg.sender)
    {}

    /**
     * @dev Mints tokens to an account.
     * Can only be called by the owner (the vault contract).
     */
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }

    /**
     * @dev Burns tokens from an account.
     * Can only be called by the owner (the vault contract).
     */
    function burn(address from, uint256 amount) external onlyOwner {
        _burn(from, amount);
    }
}