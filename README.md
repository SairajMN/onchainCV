# OnchainCV - SkillNFT

ERC-721 Soulbound Skill Credential NFTs for verifiable on-chain credentials.

This project deploys soulbound NFTs that represent skills or credentials, designed to be non-transferable to maintain credential integrity. Only admins can mint, and owners/admins can revoke or burn credentials.

## Overview

### Key Features
- **Soulbound**: Non-transferable tokens (transfer hooks revert with custom error)
- **Minting**: Server-signer controlled (admin only)
- **Revocation**: Owner/Admin can revoke (either flag or burn configurable)
- **Pause**: Emergency pause for minting
- **Upgradeable Variant**: UUPS pattern for future upgrades

### Security Design Rationale
- Soulbound ensures credentials stay with their recipient, preventing speculative trading that undermines proof-of-skill
- Admin role (server signer) for minting, buffered by owner's control over admin rotation
- Owner (multisig recommended) controls critical functions
- Custom errors for gas savings and clear revert reasons
- No tx.origin usage; careful with delegatecall in proxies

## Contracts

### SkillNFT.sol
Non-upgradeable ERC-721 soulbound NFT implementation.

**Deploy to Testnet**: Recommended for initial testing. Non-upgradeable to reduce complexity.

### SkillNFTUUPS.sol
Upgradeable (UUPS) version. Use multisig as owner in production.

**Deploy to Mainnet**: Suggested for production due to upgrade capability.

### ISkillNFT.sol
Interface describing public functions.

## Roles

- **Owner**: Deployer (multisig in prod). Controls:
  - Admin rotation
  - Pause/unpause
  - Revoke function
  - Upgrade (for UUPS)
  - Set burn vs flag mode

- **Admin**: Server-signer with minting authority. Only admin can call `mintSkill`.

## Deployment

### Prerequisites
- Foundry installed
- Wallet with funds
- ENV vars set (e.g., DEPLOYER_PRIVATE_KEY, BASE_SEPOLIA_RPC_URL)

### Networks
- **Local**: `anvil` for testing
- **Base Sepolia**: Testnet deployment

### Steps

1. Set environment variables:
   ```bash
   export DEPLOYER_PRIVATE_KEY=0x...
   export BASE_SEPOLIA_RPC_URL=https://sepolia.base.org
   ```

2. For Base Sepolia:
   ```bash
   forge script script/DeploySkillNFT.s.sol:DeploySkillNFT --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $DEPLOYER_PRIVATE_KEY --broadcast --verify
   ```

3. For local anvil:
   ```bash
   anvil &
   forge script script/DeploySkillNFT.s.sol:DeploySkillNFT --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478c3 definida --broadcast
   ```

4. Verify on Base Sepolia (if --verify failed):
   ```bash
   forge verify-contract <contract_address> src/SkillNFT.sol:SkillNFT --etherscan --api-key $ETHERSCAN_API_KEY
   ```
   Use Basescan for Base Sepolia.

### Admin Key Rotation

1. **Initial Setup**: Deploy with your server-signer's address as initialAdmin.

2. **Rotation**:
   - Server calls `setAdmin(newAdmin)` on contract from owner wallet
   - Update server's private key securely
   - Confirm new admin by checking event `AdminUpdated`

3. **Security**: Keep admin private key server-side, rotate every N months.

### Revoke Policy

- **Flag Mode** (default): `revokeSkill` sets `revoked[tokenId] = true`, but token remains owned. Backend checks `isRevoked` before displaying.

- **Burn Mode**: Enable by owner calling `setBurnIfDesired(true)`. `revokeSkill` burns token (`ownerOf` returns address(0)).

- **Observable Revocation**:
  - Flag mode: Check `isRevoked(tokenId)`
  - Burn mode: Check `ownerOf(tokenId) == address(0)`

### Upgrade How-To (for UUPS only)

1. Deploy new implementation:
   ```bash
   forge create src/SkillNFTUUPS.sol:SkillNFTUUPS --private-key $DEPLOYER_PRIVATE_KEY --rpc-url $RPC_URL
   ```

2. Upgrade proxy:
   ```bash
   cast send $PROXY_ADDRESS "upgradeTo(address)" $NEW_IMPL_ADDRESS --private-key $DEPLOYER_PRIVATE_KEY --rpc-url $RPC_URL
   ```

3. Initialize new state if needed (add initializer in new version).

**Downtime**: Zero. Upgrade affects only future interactions.

**Safety**: Test upgrade in script before deploying.

## Testing

### Run Tests
```bash
forge test
```

### Coverage
```bash
forge coverage
```

### Gas Report
```bash
forge snapshot
```

### Fuzzing
Built-in fuzz tests for invariants.

## Security & Audit

### Mitigation
- **Reorgs**: Backend waits 6 blocks confirmation, verifies `SkillMinted` event with retries.
- **Nonces**: Use sequential queuing for server-signer to prevent replay (design nonce handling).

### Assertions
- Transfers always revert
- Only admin can mint
- Revocation observable per mode
- Paused state blocks mint
- Admin rotation emits event

### Known Limitations
- Token enumeration: Expensive on-chain; recommend off-chain indexer.
- Large metadata URIs: Supported but ensure <3k gas.
- Reentrancy: No external calls, safe.

### Incident Response Runbook
1. **Pause**: Owner pauses contract immediately.
2. **Rotate Admin**: Set new admin to halt compromised minting.
3. **Upgrade**: Deploy fix if bug found.
4. **Resume**: Unpause after mitigation.

### Audit Folder
- See `audit/` for Slither reports, MythX stubs.
- Manual review for custom errors alignment, no stale storage.

## Architecture Note
For "onchain resume": Tokens are non-fungible skills, backend needs to scan events like `SkillMinted` and filter revoked to build user profiles. Direct on-chain enumeration (e.g., `tokenOfOwnerByIndex`) is inefficient for large sets.
```
