//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC721Upgradeable, ERC721URIStorageUpgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC721/extensions/ERC721URIStorageUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {IERC721} from "@openzeppelin/contracts/interfaces/IERC721.sol";
import {ISkillNFT} from "./interfaces/ISkillNFT.sol";

/// @title SkillNFTUUPS - Upgradeable Soulbound Skill Credential NFT
/// @dev Upgradeable (UUPS) version of SkillNFT. Use initializer instead of constructor.
/// Security: Owner must be multisig in production for upgrade control.
/// Upgrade pattern: Only owner can upgrade; use new implementation and call proxy.upgradeTo(newImpl).
contract SkillNFTUUPS is Initializable, ERC721URIStorageUpgradeable, OwnableUpgradeable, PausableUpgradeable, UUPSUpgradeable, ISkillNFT {
    /// @dev Custom errors for gas efficiency and clear error handling
    error AddressZero();
    error TokenRevoked(uint256 tokenId);
    error SoulboundTransfer(address spender, address from, address to);
    error MintPaused();
    error NotAdmin();
    error UnauthorizedRevoke(address caller, uint256 tokenId);

    /// @notice Emitted when admin is updated
    event AdminUpdated(address indexed oldAdmin, address indexed newAdmin);
    /// @notice Emitted when a skill NFT is minted
    event SkillMinted(address indexed to, uint256 indexed tokenId, string metadataUri);
    /// @notice Emitted when a skill is revoked
    event SkillRevoked(uint256 indexed tokenId, address indexed by, string reason);

    /// @dev Admin address with sole mint authority
    address public admin;

    /// @dev Mapping of token ID to revocation status
    mapping(uint256 => bool) public revoked;

    /// @dev Counter for token IDs (starts at 0)
    uint256 public tokenCounter;

    /// @dev If true, revocation burns the token; if false, flags as revoked
    bool public burnIfDesired;

    /// @dev Disable initializers to prevent uninitialized initialization
    constructor() {
        _disableInitializers();
    }

    /// @notice Initializer (replaces constructor for upgradeable contracts)
    /// @dev Sets name, symbol, owner (deployer), initial admin
    /// Security reasoning: InitialAdmin must be non-zero to prevent lockout; owner controls upgrades.
    function initialize(
        string memory name,
        string memory symbol,
        address initialAdmin
    ) public initializer {
        if (initialAdmin == address(0)) revert AddressZero();

        __ERC721URIStorage_init();
        __ERC721_init(name, symbol);
        __Ownable_init(_msgSender());
        __Pausable_init();

        admin = initialAdmin;
        tokenCounter = 0;
        burnIfDesired = false;
    }

    /// @notice Authorize upgrade (only owner)
    /// @param newImplementation New implementation address
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    /// @notice Set new admin address (only owner)
    function setAdmin(address newAdmin) external onlyOwner {
        if (newAdmin == address(0)) revert AddressZero();
        emit AdminUpdated(admin, newAdmin);
        admin = newAdmin;
    }

    /// @notice Set whether revoke burns or flags (only owner)
    function setBurnIfDesired(bool _burnIfDesired) external onlyOwner {
        burnIfDesired = _burnIfDesired;
    }

    /// @notice Mint a new skill credential NFT (only admin, not paused)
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
    function pause() external onlyOwner {
        _pause();
    }

    /// @notice Unpause minting (only owner)
    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Override ERC721 tokenURI
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        return ERC721URIStorageUpgradeable.tokenURI(tokenId);
    }

    /// @notice Check if token is revoked
    function isRevoked(uint256 tokenId) public view returns (bool) {
        return revoked[tokenId];
    }

    /// @notice Return current paused state
    function paused() public view override(ISkillNFT, PausableUpgradeable) returns (bool) {
        return PausableUpgradeable.paused();
    }

    /// @notice Override transferFrom to make soulbound
    function transferFrom(address _from, address _to, uint256 _tokenId) public view override(IERC721, ERC721Upgradeable) {
        revert SoulboundTransfer(_msgSender(), _from, _to);
    }

    /// @notice Override safeTransferFrom to make soulbound
    function safeTransferFrom(address _from, address _to, uint256 _tokenId, bytes memory _data) public view override(IERC721, ERC721Upgradeable) {
        revert SoulboundTransfer(_msgSender(), _from, _to);
    }

    function approve(address _spender, uint256 _tokenId) public view override(IERC721, ERC721Upgradeable) {
        revert SoulboundTransfer(_spender, ownerOf(_tokenId), _spender);
    }

    function setApprovalForAll(address _operator, bool _approved) public view override(IERC721, ERC721Upgradeable) {
        revert SoulboundTransfer(_operator, _msgSender(), _msgSender());
    }

    function supportsInterface(bytes4 interfaceId) public view override(IERC165, ERC721URIStorageUpgradeable) returns (bool) {
        return super.supportsInterface(interfaceId) || interfaceId == type(ISkillNFT).interfaceId;
    }

    function _update(address to, uint256 tokenId, address auth) internal override whenNotPaused returns (address) {
        if (revoked[tokenId]) revert TokenRevoked(tokenId);
        address previousOwner = super._update(to, tokenId, auth);
        return previousOwner;
    }
}
