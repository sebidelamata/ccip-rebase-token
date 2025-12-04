// SPDX-License-Identifier: MIT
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

import {RebaseToken} from "../src/RebaseToken.sol";
import {Vault} from "../src/Vault.sol";
import {IRebaseToken} from "../src/interfaces/IRebaseToken.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {Test, console} from "forge-std/Test.sol";
import {CCIPLocalSimulatorFork, Register} from "@chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {RegistryModuleOwnerCustom} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {TokenAdminRegistry} from "@ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";
import {IERC20} from "@ccip/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/token/ERC20/IERC20.sol";
import {TokenPool} from "@ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {RateLimiter} from "@ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol"; 

contract CrosschainTest is Test{

    ////////////////////////////
    // Storage Variables ///////
    ////////////////////////////

    //
    // immutable vairables
    // 

    address immutable owner = makeAddr("owner");

    //
    // storage vairables
    // 

    uint256 s_sepoliaFork;
    uint256 s_arbSepoliaFork;
    CCIPLocalSimulatorFork s_ccipLocalSimulatorFork;
    RebaseToken s_sepoliaToken;
    RebaseToken s_arbSepoliaToken;
    Vault s_sepoliaVault;
    RebaseTokenPool s_sepoliaPool;
    RebaseTokenPool s_arbSepoliaPool;
    Register.NetworkDetails s_sepoliaNetwork;
    Register.NetworkDetails s_arbSepoliaNetwork;

    ////////////////////
    // Functions ///////
    ////////////////////

    function setUp() public {
        s_sepoliaFork = vm.createSelectFork("sepolia-eth");
        s_arbSepoliaFork = vm.createFork("arb-sepolia");

        s_ccipLocalSimulatorFork = new CCIPLocalSimulatorFork();
        vm.makePersistent(address(s_ccipLocalSimulatorFork));

        // depploy and configure on sepolia
        s_sepoliaNetwork = s_ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startPrank(owner);
        s_sepoliaToken = new RebaseToken();
        s_sepoliaVault = new Vault(IRebaseToken(address(s_sepoliaToken)));
        s_sepoliaPool = new RebaseTokenPool(
            IERC20(address(s_sepoliaToken)),
            new address[](0),
            s_sepoliaNetwork.rmnProxyAddress,
            s_sepoliaNetwork.routerAddress
        );
        s_sepoliaToken.grantMintAndBurnRole(address(s_sepoliaVault));
        s_sepoliaToken.grantMintAndBurnRole(address(s_sepoliaPool));
        RegistryModuleOwnerCustom(s_sepoliaNetwork.registryModuleOwnerCustomAddress).registerAdminViaOwner(address(s_sepoliaToken)); 
        TokenAdminRegistry(s_sepoliaNetwork.tokenAdminRegistryAddress).acceptAdminRole(address(s_sepoliaToken));
        TokenAdminRegistry(s_sepoliaNetwork.tokenAdminRegistryAddress).setPool(address(s_sepoliaToken), address(s_sepoliaPool));
    

        // depploy and configure on arb sepolia
        vm.selectFork(s_arbSepoliaFork);
        s_arbSepoliaNetwork = s_ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startPrank(owner);
        s_arbSepoliaToken = new RebaseToken();
        s_arbSepoliaPool = new RebaseTokenPool(
            IERC20(address(s_arbSepoliaToken)),
            new address[](0),
            s_arbSepoliaNetwork.rmnProxyAddress,
            s_arbSepoliaNetwork.routerAddress
        );
        s_arbSepoliaToken.grantMintAndBurnRole(address(s_arbSepoliaPool));
        RegistryModuleOwnerCustom(s_arbSepoliaNetwork.registryModuleOwnerCustomAddress).registerAdminViaOwner(address(s_arbSepoliaToken)); 
        TokenAdminRegistry(s_arbSepoliaNetwork.tokenAdminRegistryAddress).acceptAdminRole(address(s_arbSepoliaToken));
        TokenAdminRegistry(s_sepoliaNetwork.tokenAdminRegistryAddress).setPool(address(s_arbSepoliaToken), address(s_arbSepoliaPool));
        
        configureTokenPool(
            s_sepoliaFork, 
            address(s_sepoliaPool), 
            s_arbSepoliaNetwork.chainSelector, 
            address(s_arbSepoliaPool), 
            address(s_arbSepoliaToken)
        );
        configureTokenPool(
            s_arbSepoliaFork,
            address(s_arbSepoliaPool),
            s_sepoliaNetwork.chainSelector,
            address(s_sepoliaPool),
            address(s_sepoliaToken)
        );
        vm.stopPrank();
    }

    // helper function to configure a token pool
    function configureTokenPool(
        uint256 _fork, 
        address _localPool, 
        uint64 _remoteChainSelector,
        address _remotePool,
        address _remoteToken 
    ) public {
        // make sure we are on the correct fork
        vm.selectFork(_fork);
        vm.prank(owner);
        TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1);
        // struct ChainUpdate {
        //     uint64 remoteChainSelector; // ──╮ Remote chain selector
        //     bool allowed; // ────────────────╯ Whether the chain should be enabled
        //     bytes remotePoolAddress; //        Address of the remote pool, ABI encoded in the case of a remote EVM chain.
        //     bytes remoteTokenAddress; //       Address of the remote token, ABI encoded in the case of a remote EVM chain.
        //     RateLimiter.Config outboundRateLimiterConfig; // Outbound rate limited config, meaning the rate limits for all of the onRamps for the given chain
        //     RateLimiter.Config inboundRateLimiterConfig; // Inbound rate limited config, meaning the rate limits for all of the offRamps for the given chain
        // }
        chainsToAdd[0] = TokenPool.ChainUpdate({
            remoteChainSelector: _remoteChainSelector,
            allowed: true,
            remotePoolAddress: abi.encode(_remotePool),
            remoteTokenAddress: abi.encode(_remoteToken),
            // struct Config {
            //     bool isEnabled; // Indication whether the rate limiting should be enabled
            //     uint128 capacity; // ────╮ Specifies the capacity of the rate limiter
            //     uint128 rate; //  ───────╯ Specifies the rate of the rate limiter
            // }
            outboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: false,
                capacity: 0,
                rate: 0
            }),
            inboundRateLimiterConfig: RateLimiter.Config({
                isEnabled: false,
                capacity: 0,
                rate: 0
            })
        });
        TokenPool(_localPool).applyChainUpdates(chainsToAdd);

    }

    
}

