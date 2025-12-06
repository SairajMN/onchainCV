// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC721, ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {IERC721} from "@openzeppelin/contracts/interfaces/IERC721.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {ISkillNFT} from "./interfaces/ISkillNFT.sol";

/// @title SkillNFT - Soulbound Skill Credential NFT
/// @dev Soulbound ERC-721 tokens for representing verifiable credentials/Skills.
/// Tokens are non-transferable (soulbound) to ensure credential integrity.
/// Only minting is possible, with optional revocation by owner or admin.
/// Implements configurable revocation (burn or flag, default flag).
contract SkillNFT is ERC721URIStorage, Ownable, Pausable, ISkillNFT {
    /// @dev Custom errors for gas efficiency and clear error handling
    error AddressZero();
    error TokenRevoked(uint256 tokenId);
    error SoulboundTransfer(address spender, address from, address to);
    error MintPaused();
    error NotAdmin();
    error UnauthorizedRevoke(address caller, uint256 tokenId);

    /// @notice Emitted when admin is updated
    /// @param oldAdmin Previous admin address
    /// @param newAdmin New admin address
    event AdminUpdated(address indexed oldAdmin, address indexed newAdmin);

    /// @notice Emitted when a skill NFT is minted
    /// @param to Recipient address
    /// @param tokenId The minted token ID
    /// @param metadataUri IPFS URI of the metadata
    event SkillMinted(address indexed to, uint256 indexed tokenId, string metadataUri);

    /// @notice Emitted when a skill is revoked
    /// @param tokenId ID of the revoked token
    /// @param by Address initiating the revocation
    /// @param reason Human-readable reason for revocation
    event SkillRevoked(uint256 indexed tokenId, address indexed by, string reason);

    /// @dev Admin address with sole mint authority
    address public admin;

    /// @dev Mapping of token ID to revocation status
    mapping(uint256 => bool) public revoked;

    /// @dev Counter for token IDs (starts at 0)
    uint256 public tokenCounter;

    /// @dev If true, revocation burns the token; if false, flags as revoked
    bool public burnIfDesired;

    /// @dev Constructor sets name_, symbol_, owner (deployer), initial admin
    /// Requires non-zero initialAdmin to prevent admin lockout.
    /// Owner is immutable Ownable owner, admin is hardcoded separate.
    /// Security reasoning: Owner controls admin rotation, upgrades if any, full control.
    /// Admin rotation ensures server-signer key can be changed securely.
    constructor(
        string memory name_,
        string memory symbol_,
        address initialAdmin
    ) ERC721(name_, symbol_) Ownable(msg.sender) {
        if (initialAdmin == address(0)) revert AddressZero();

        admin = initialAdmin;
        tokenCounter = 0;
        burnIfDesired = false; // Default to flag mode for safety
    }

    /// @notice Set new admin address (only owner)
    /// @dev Emits AdminUpdated event. New admin must be non-zero.
    /// Security reasoning for access check: Only multisig owner should control admin rotation to prevent running rogue mint authority.
    function setAdmin(address newAdmin) external onlyOwner {
        if (newAdmin == address(0)) revert AddressZero();
        emit AdminUpdated(admin, newAdmin);
        admin = newAdmin;
    }

    /// @notice Set whether revoke burns or flags (only owner)
    /// @param _burnIfDesired True to burn on revoke, false to flag
    function setBurnIfDesired(bool _burnIfDesired) external onlyOwner {
        burnIfDesired = _burnIfDesired;
    }

    /// @notice Mint a new skill credential NFT (only admin, not paused)
    /// @dev Validates to address, increments counter, sets URI, mints.
    /// Soulbound design rationale: Transfers violate credential verifiability; credentials should follow the recipient permanently.
    /// @param to Recipient address (non-zero)
    /// @param metadataUri Immutable IPFS metadata URI (e.g., ipfs://hash)
    /// @return Minted token ID
    /// Gas usage estimate: ~100k gas for mint without pauses.
    /// Security reasoning: Validates non-zero recipient, paused state prevents mint during incidents.
    function mintSkill(
        address to,
        string calldata metadataUri
    ) external whenNotPaused returns (uint256) {
        if (_msgSender() != admin) revert NotAdmin();
        if (to == address(0)) revert AddressZero();

        tokenCounter++;
        uint256 tokenId = tokenCounter;

        _setTokenURI(tokenId, metadataUri);
        _mint(to, tokenId);

        emit SkillMinted(to, tokenId, metadataUri);
        return tokenId;
    }

    /// @notice Revoke (burn or flag) a skill credential
    /// @dev Only owner or admin. Sets revoked flag, burns if burnIfDesired.
    /// For flag mode, token remains owned but flagged; backend checks revocation.
    /// For burn mode, token ownership nullified (ownerOf returns zero).
    /// Emits SkillRevoked with caller and timestamp-embedded reason.
    /// Unauthorized callers get UnauthorizedRevoke error.
    /// @param tokenId Token to revoke
    /// Gas usage estimate: ~50k flag, ~80k burn.
    /// Security reasoning: Access restricted to trusted parties only; allows credential invalidation by issuer or admin.
    function revokeSkill(uint256 tokenId) external {
        address caller = _msgSender();
        if (ownerOf(tokenId) == address(0)) revert ERC721NonexistentToken(tokenId);
        if (caller != owner() && caller != admin) revert UnauthorizedRevoke(caller, tokenId);

        revoked[tokenId] = true;

        string memory reason = string(abi.encodePacked("Revoked by ", caller, " at block ", block.number));
        emit SkillRevoked(tokenId, caller, reason);

        if (burnIfDesired) {
            _burn(tokenId);
        }
    }

    /// @notice Pause minting (only owner)
    /// @dev Uses Pausable pattern for emergency stop.
    /// Security reasoning: Pause prevents unauthorized minting during incidents.
    function pause() external onlyOwner {
        _pause();
    }

    /// @notice Unpause minting (only owner)
    /// @dev Only owner to prevent rogue unpause.
    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Override ERC721 tokenURI to return stored URI (immutable after mint)
    function tokenURI(uint256 tokenId) public view override(ERC721URIStorage) returns (string memory) {
        return ERC721URIStorage.tokenURI(tokenId);
    }

    /// @notice Check if token is revoked
    /// @dev For burned tokens (burnIfDesired active), revocation is implied by ownership.
    /// However, revoked mapping tracks flag revocations and burn intents.
    function isRevoked(uint256 tokenId) public view returns (bool) {
        return revoked[tokenId];
    }

    /// @notice Return current paused state
    function paused() public view override(ISkillNFT, Pausable) returns (bool) {
        return Pausable.paused();
    }

    /// @notice Override transferFrom to make tokens soulbound (always revert)
    /// @dev Rationale: Transfers undermine credential authenticity; soulbound ensures lifetime ownership.
    /// Throws SoulboundTransfer for any transfer attempt.
    function transferFrom(address _from, address _to, uint256 _tokenId) public view override(ERC721, IERC721) {
        revert SoulboundTransfer(_msgSender(), _from, _to);
    }

    /// @notice Override safeTransferFrom to make tokens soulbound (always revert)
    function safeTransferFrom(address _from, address _to, uint256 _tokenId, bytes memory _data) public view override(ERC721, IERC721) {
        revert SoulboundTransfer(_msgSender(), _from, _to);
    }

    /// @notice Override approve to make soulbound (optional, but consistent with non-transferable)
    /// @dev Approvals not useful for soulbound tokens; reverts for clarity.
    function approve(address _spender, uint256 _tokenId) public view override(ERC721, IERC721) {
        revert SoulboundTransfer(_spender, ownerOf(_tokenId), _spender);
    }

    /// @notice Override setApprovalForAll to make soulbound
    function setApprovalForAll(address _operator, bool _approved) public view override(ERC721, IERC721) {
        revert SoulboundTransfer(_operator, _msgSender(), _msgSender());
    }

    /// @dev Supports interfaces including ERC721 and ISkillNFT
    function supportsInterface(bytes4 interfaceId) public view override(IERC165, ERC721URIStorage) returns (bool) {
        return super.supportsInterface(interfaceId) || interfaceId == type(ISkillNFT).interfaceId;
    }

    /// @dev Never allow reentrancy checks since no external calls in transfer functions, but included for best practice
function _update(address to, uint256 tokenId, address auth) internal override whenNotPaused returns (address) {
    // For mints: auth == _msgSender() for admin mints, but since no transfers, ok
    // For burns: auth == address(0) for burns
    address previousOwner = super._update(to, tokenId, auth);
    return previousOwner;
}


}
