// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {SkillNFT} from "../src/SkillNFT.sol";
import {SkillNFTUUPS} from "../src/SkillNFTUUPS.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeploySkillNFT is Script {
    string constant NAME = "Skill Credential NFT";
    string constant SYMBOL = "SKILLNFT";
    address constant INITIAL_ADMIN = 0x4B20993Bc481177ec7E8f571ceCaE8A9e22C02db; // Example admin address, replace with actual

    // For local: anvil account 0
    // uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");

    function run() external {
        // Use actual private key in production, or use anvil default
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // Deploy non-upgradeable version
        SkillNFT skillNft = new SkillNFT(NAME, SYMBOL, INITIAL_ADMIN);
        console.log("Non-upgradeable SkillNFT deployed at:", address(skillNft));

        // Deploy upgradeable version
        // Step 1: Deploy implementation
        SkillNFTUUPS implementation = new SkillNFTUUPS();
        console.log("SkillNFTUUPS implementation deployed at:", address(implementation));

        // Step 2: Initialize data
        bytes memory initData = abi.encodeCall(SkillNFTUUPS.initialize, (NAME, SYMBOL, INITIAL_ADMIN));

        // Step 3: Deploy proxy
        ERC1967Proxy proxy = new ERC1967Proxy(address(implementation), initData);
        console.log("SkillNFTUUPS proxy deployed at:", address(proxy));

        // Can call functions via proxy
        SkillNFTUUPS skillup = SkillNFTUUPS(payable(address(proxy)));
        console.log("Upgradeable SkillNFT name:", skillup.name());
        console.log("Upgradeable SkillNFT owner:", skillup.owner());

        vm.stopBroadcast();
    }
}
