// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {SkillNFT} from "../src/SkillNFT.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

contract SkillNFTTest is Test {
    error ERC721NonexistentToken(uint256 tokenId);

    SkillNFT skillNft;
    address owner = makeAddr("owner");
    address admin = makeAddr("admin");
    address user1 = makeAddr("user1");
    address user2 = makeAddr("user2");
    address zero = address(0);

    string constant NAME = "Skill Credential NFT";
    string constant SYMBOL = "SKILLNFT";
    string constant METADATA_URI = "ipfs://QmTest123";

    event SkillMinted(address indexed to, uint256 indexed tokenId, string metadataUri);
    event AdminUpdated(address indexed oldAdmin, address indexed newAdmin);
    event SkillRevoked(uint256 indexed tokenId, address indexed by, string reason);

    function setUp() public {
        vm.prank(owner);
        // Deploy contract
        skillNft = new SkillNFT(NAME, SYMBOL, admin);
        // Assert initial state
        assertEq(skillNft.name(), NAME);
        assertEq(skillNft.symbol(), SYMBOL);
        assertEq(skillNft.owner(), owner);
        assertEq(skillNft.admin(), admin);
        assertEq(skillNft.paused(), false);
        assertEq(skillNft.burnIfDesired(), false);
        assertEq(skillNft.tokenCounter(), 0);
    }

    // Constructor tests
    function testConstructor() public view {
        assertEq(skillNft.name(), NAME);
        assertEq(skillNft.symbol(), SYMBOL);
        assertEq(skillNft.owner(), owner);
        assertEq(skillNft.admin(), admin);
    }

    function testConstructorZeroAdmin() public {
        vm.expectRevert(SkillNFT.AddressZero.selector);
        new SkillNFT(NAME, SYMBOL, address(0));
    }

    // setAdmin tests
    function testSetAdmin() public {
        address newAdmin = makeAddr("newAdmin");
        vm.prank(owner);
        vm.expectEmit(true, true, false, false);
        emit AdminUpdated(admin, newAdmin);
        skillNft.setAdmin(newAdmin);
        assertEq(skillNft.admin(), newAdmin);
    }

    function testSetAdminNotOwner() public {
        address newAdmin = makeAddr("newAdmin");
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        skillNft.setAdmin(newAdmin);
    }

    function testSetAdminZeroAddress() public {
        vm.prank(owner);
        vm.expectRevert(SkillNFT.AddressZero.selector);
        skillNft.setAdmin(address(0));
    }

    // setBurnIfDesired tests
    function testSetBurnIfDesired() public {
        vm.prank(owner);
        skillNft.setBurnIfDesired(true);
        assertEq(skillNft.burnIfDesired(), true);
    }

    function testSetBurnIfDesiredNotOwner() public {
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        skillNft.setBurnIfDesired(true);
    }

    // mintSkill tests
    function testMintSkill() public {
        vm.prank(admin);
        vm.expectEmit(true, true, false, false);
        emit SkillMinted(user1, 1, METADATA_URI);
        uint256 tokenId = skillNft.mintSkill(user1, METADATA_URI);
        assertEq(tokenId, 1);
        assertEq(skillNft.tokenCounter(), 1);
        assertEq(skillNft.ownerOf(1), user1);
        assertEq(skillNft.tokenURI(1), METADATA_URI);
        assertEq(skillNft.isRevoked(1), false);
    }

    function testMintSkillNotAdmin() public {
        vm.prank(user1);
        vm.expectRevert(SkillNFT.NotAdmin.selector);
        skillNft.mintSkill(user2, METADATA_URI);
    }

    function testMintSkillZeroRecipient() public {
        vm.prank(admin);
        vm.expectRevert(SkillNFT.AddressZero.selector);
        skillNft.mintSkill(zero, METADATA_URI);
    }

    function testMintSkillPaused() public {
        vm.prank(owner);
        skillNft.pause();
        vm.prank(admin);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        skillNft.mintSkill(user1, METADATA_URI);
    }

    function testMintMultiple() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, "ipfs://1");
        assertEq(skillNft.tokenCounter(), 1);

        vm.prank(admin);
        skillNft.mintSkill(user2, "ipfs://2");
        assertEq(skillNft.tokenCounter(), 2);
        assertEq(skillNft.ownerOf(1), user1);
        assertEq(skillNft.ownerOf(2), user2);
    }

    // revokeSkill tests - flag mode (default)
    function testRevokeSkillFlagMode() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(owner);
        string memory expectedReason = vm.toString(abi.encodePacked("Revoked by ", vm.toString(owner), " at block ", vm.toString(block.number)));
        vm.expectEmit(true, true, false, true);
        emit SkillRevoked(1, owner, expectedReason);
        skillNft.revokeSkill(1);

        assertEq(skillNft.ownerOf(1), user1); // Still owned
        assertEq(skillNft.isRevoked(1), true);
    }

    function testRevokeSkillBurnMode() public {
        vm.prank(owner);
        skillNft.setBurnIfDesired(true);

        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(owner);
        string memory expectedReason = vm.toString(abi.encodePacked("Revoked by ", vm.toString(owner), " at block ", vm.toString(block.number)));
        vm.expectEmit(true, true, false, true);
        emit SkillRevoked(1, owner, expectedReason);
        skillNft.revokeSkill(1);

        // Now burned
        vm.expectRevert(ERC721NonexistentToken.selector);
        skillNft.ownerOf(1);
        assertEq(skillNft.isRevoked(1), true); // Mapping remains
    }

    function testRevokeSkillNotAuthorized() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(user2);
        vm.expectRevert(abi.encodeWithSelector(SkillNFT.UnauthorizedRevoke.selector, user2, 1));
        skillNft.revokeSkill(1);
    }

    function testRevokeSkillNonexistent() public {
        vm.prank(owner);
        vm.expectRevert(ERC721NonexistentToken.selector);
        skillNft.revokeSkill(999);
    }

    // tokenURI tests
    function testTokenURI() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);
        assertEq(skillNft.tokenURI(1), METADATA_URI);
    }

    function testTokenURINotMinted() public {
        vm.expectRevert(ERC721NonexistentToken.selector);
        skillNft.tokenURI(1);
    }

    // Soulbound transfer tests
    function testTransferFromReverts() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(SkillNFT.SoulboundTransfer.selector, user1, user1, user2));
        skillNft.transferFrom(user1, user2, 1);
    }

    function testSafeTransferFromReverts() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(SkillNFT.SoulboundTransfer.selector, user1, user1, user2));
        skillNft.safeTransferFrom(user1, user2, 1, "");
    }

    function testApproveReverts() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(SkillNFT.SoulboundTransfer.selector, user2, user1, user2));
        skillNft.approve(user2, 1);
    }

    function testSetApprovalForAllReverts() public {
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(SkillNFT.SoulboundTransfer.selector, user2, user1, user1));
        skillNft.setApprovalForAll(user2, true);
    }

    // Pause/unpause tests
    function testPauseUnpause() public {
        vm.prank(owner);
        skillNft.pause();
        assertEq(skillNft.paused(), true);

        vm.prank(owner);
        skillNft.unpause();
        assertEq(skillNft.paused(), false);
    }

    function testPauseNotOwner() public {
        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        skillNft.pause();
    }

    function testUnpauseNotOwner() public {
        vm.prank(owner);
        skillNft.pause();

        vm.prank(user1);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user1));
        skillNft.unpause();
    }

    // SupportsInterface tests
    function testSupportsInterface() public view {
        assertTrue(skillNft.supportsInterface(0x80ac58cd)); // ERC721
        assertTrue(skillNft.supportsInterface(0x24fa4529)); // SkillNFT
    }

    // Edge cases
    function testMultipleMints() public {
        for (uint i = 1; i <= 5; i++) {
            vm.prank(admin);
            skillNft.mintSkill(user1, string(abi.encodePacked(METADATA_URI, vm.toString(i))));
            assertEq(skillNft.tokenCounter(), i);
        }
    }

    function testTokenURIUnchangedAfterRevoke() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);
        assertEq(skillNft.tokenURI(1), METADATA_URI);

        vm.prank(owner);
        skillNft.revokeSkill(1);
        assertEq(skillNft.tokenURI(1), METADATA_URI); // URI unchanged
    }

    function testReRevoke() public {
        vm.prank(admin);
        skillNft.mintSkill(user1, METADATA_URI);

        vm.prank(owner);
        skillNft.revokeSkill(1);
        assertEq(skillNft.isRevoked(1), true);

        // Re-revoke should work
        skillNft.revokeSkill(1);
        assertEq(skillNft.isRevoked(1), true);
    }
}
