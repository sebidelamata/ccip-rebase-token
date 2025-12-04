// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.24;

// Layout of Contract:
// version
// imports
// errors
// interfaces, libraries, contracts
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// internal & private view & pure functions
// external & public view & pure functions

//////////////////
// Imports ///////
//////////////////
import {Script} from "forge-std/Script.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {Vault} from "../src/Vault.sol";
import {IRebaseToken} from "../src/interfaces/IRebaseToken.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {RegistryModuleOwnerCustom} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {TokenAdminRegistry} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";

contract TokenAndPoolDeployer is Script {

    function run() external returns(RebaseToken rebaseToken, RebaseTokenPool rebaseTokenPool){
        CCIPLocalSimulatorFork ccipLocalSimulatorFork = new CCIPLocalSimulatorFork();
        Register.NetworkDetails memory networkDetails = ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startBroadcast();
        rebaseToken = new RebaseToken();
        rebaseTokenPool = new RebaseTokenPool(
            IERC20(address(rebaseToken)), 
            new address[](0), 
            networkDetails.rmnProxyAddress,
            networkDetails.routerAddress
        );
        rebaseToken.grantMintAndBurnRole(address(rebaseTokenPool));
        RegistryModuleOwnerCustom s_registryModuleOwnerCustomSepolia = RegistryModuleOwnerCustom(networkDetails.registryModuleOwnerCustomAddress);
        s_registryModuleOwnerCustomSepolia.registerAdminViaOwner(address(rebaseToken)); 
        TokenAdminRegistry s_tokenAdminRegistrySepolia = TokenAdminRegistry(networkDetails.tokenAdminRegistryAddress);
        s_tokenAdminRegistrySepolia.acceptAdminRole(address(rebaseToken));
        s_tokenAdminRegistrySepolia.setPool(address(rebaseToken), address(rebaseTokenPool));
        vm.stopBroadcast();
    }

}


// split this up because we only want the vault on the source chain
contract VaultDeployer is Script {

    function run(address _rebaseToken) external returns(Vault vault){
        vm.startBroadcast();
        vault = new Vault(IRebaseToken(_rebaseToken));
        IRebaseToken(_rebaseToken).grantMintAndBurnRole(address(vault));
        vm.stopBroadcast();
    }


}