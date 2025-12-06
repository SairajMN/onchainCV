// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";

/// @title SkillNFT Interface
/// @dev Interface for SkillNFT (soulbound credential NFTs)
interface ISkillNFT is IERC721 {
    /// @notice Sets a new admin address
    /// @param newAdmin The address of the new admin
    function setAdmin(address newAdmin) external;

    /// @notice Mints a new skill credential NFT
    /// @param to The recipient address
    /// @param metadataUri The IPFS URI for the metadata
    /// @return The token ID of the newly minted NFT
    function mintSkill(
        address to,
        string calldata metadataUri
    ) external returns (uint256);

    /// @notice Revokes a skill credential (either burns or flags as revoked)
    /// @param tokenId The token ID to revoke
    function revokeSkill(uint256 tokenId) external;

    /// @notice Pauses all minting operations
    function pause() external;

    /// @notice Unpauses minting operations
    function unpause() external;

    /// @notice Retrieves the current admin address
    /// @return The admin address
    function admin() external view returns (address);

    /// @notice Checks if a token is revoked
    /// @param tokenId The token ID to check
    /// @return True if revoked, false otherwise
    function isRevoked(uint256 tokenId) external view returns (bool);

    /// @notice Checks if the contract is paused
    /// @return True if paused, false otherwise
    function paused() external view returns (bool);
}
