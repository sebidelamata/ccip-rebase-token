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
import {Client} from "@ccip/contracts/src/v0.8/ccip/libraries/Client.sol"; 
import {IRouterClient} from "@ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";

contract CrosschainTest is Test{

    ////////////////////////////
    // Storage Variables ///////
    ////////////////////////////

    //
    // constant vairables
    // 

    uint256 constant SEND_VALUE = 1e5;

    //
    // immutable vairables
    // 

    address immutable i_owner = makeAddr("owner");
    address immutable i_user = makeAddr("user");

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
    RegistryModuleOwnerCustom s_registryModuleOwnerCustomSepolia;
    RegistryModuleOwnerCustom s_registryModuleOwnerCustomArbSepolia;
    TokenAdminRegistry s_tokenAdminRegistrySepolia;
    TokenAdminRegistry s_tokenAdminRegistryArbSepolia;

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
        vm.startPrank(i_owner);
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
        s_registryModuleOwnerCustomSepolia = RegistryModuleOwnerCustom(s_sepoliaNetwork.registryModuleOwnerCustomAddress);
        s_registryModuleOwnerCustomSepolia.registerAdminViaOwner(address(s_sepoliaToken)); 
        s_tokenAdminRegistrySepolia = TokenAdminRegistry(s_sepoliaNetwork.tokenAdminRegistryAddress);
        s_tokenAdminRegistrySepolia.acceptAdminRole(address(s_sepoliaToken));
        s_tokenAdminRegistrySepolia.setPool(address(s_sepoliaToken), address(s_sepoliaPool));
    

        // depploy and configure on arb sepolia
        vm.selectFork(s_arbSepoliaFork);
        s_arbSepoliaNetwork = s_ccipLocalSimulatorFork.getNetworkDetails(block.chainid);
        vm.startPrank(i_owner);
        s_arbSepoliaToken = new RebaseToken();
        s_arbSepoliaPool = new RebaseTokenPool(
            IERC20(address(s_arbSepoliaToken)),
            new address[](0),
            s_arbSepoliaNetwork.rmnProxyAddress,
            s_arbSepoliaNetwork.routerAddress
        );
        s_arbSepoliaToken.grantMintAndBurnRole(address(s_arbSepoliaPool));
        s_registryModuleOwnerCustomArbSepolia = RegistryModuleOwnerCustom(s_arbSepoliaNetwork.registryModuleOwnerCustomAddress);
        s_registryModuleOwnerCustomArbSepolia.registerAdminViaOwner(address(s_arbSepoliaToken)); 
        s_tokenAdminRegistryArbSepolia = TokenAdminRegistry(s_arbSepoliaNetwork.tokenAdminRegistryAddress);
        s_tokenAdminRegistryArbSepolia.acceptAdminRole(address(s_arbSepoliaToken));
        s_tokenAdminRegistryArbSepolia.setPool(address(s_arbSepoliaToken), address(s_arbSepoliaPool));
        
        vm.stopPrank();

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
        vm.prank(i_owner);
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

    function bridgeTokens(
        uint256 _amountToBridge,
        uint256 _localFork,
        uint256 _remoteFork,
        Register.NetworkDetails memory _localNetworkDetails,
        Register.NetworkDetails memory _remoteNetworkDetails,
        RebaseToken _localToken,
        RebaseToken _remoteToken
    ) public {
        // select the local fork
        vm.selectFork(_localFork);
        vm.startPrank(i_user);
        // struct EVMTokenAmount {
        //     address token; // token address on the local chain.
        //     uint256 amount; // Amount of tokens.
        // }
        Client.EVMTokenAmount[] memory evmTokenAmount = new Client.EVMTokenAmount[](1);
        evmTokenAmount[0] = Client.EVMTokenAmount({
            token: address(_localToken),
            amount: _amountToBridge
        });
        // If extraArgs is empty bytes, the default is 200k gas limit.
        // struct EVM2AnyMessage {
        //     bytes receiver; // abi.encode(receiver address) for dest EVM chains
        //     bytes data; // Data payload
        //     EVMTokenAmount[] tokenAmounts; // Token transfers
        //     address feeToken; // Address of feeToken. address(0) means you will send msg.value.
        //     bytes extraArgs; // Populate this with _argsToBytes(EVMExtraArgsV2)
        // }
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(i_user),
            data: "",
            tokenAmounts: evmTokenAmount,
            feeToken: _localNetworkDetails.linkAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({
                gasLimit: 500_000
            }))
        });
        uint256 fee = IRouterClient(_localNetworkDetails.routerAddress).getFee(_remoteNetworkDetails.chainSelector, message);
        vm.stopPrank();
        // get link
        s_ccipLocalSimulatorFork.requestLinkFromFaucet(i_user, fee);

        vm.startPrank(i_user);

        IERC20(_localNetworkDetails.linkAddress).approve(_localNetworkDetails.routerAddress, fee);

        IERC20(address(_localToken)).approve(_localNetworkDetails.routerAddress, _amountToBridge);

        uint256 localBalanceBefore = _localToken.balanceOf(i_user);
         
        IRouterClient(_localNetworkDetails.routerAddress).ccipSend(_remoteNetworkDetails.chainSelector, message);

        uint256 localBalanceAfter = _localToken.balanceOf(i_user);
        assertEq(localBalanceAfter, localBalanceBefore - _amountToBridge);
        vm.stopPrank();

        vm.selectFork(_remoteFork);
        // make sure message has bridged
        vm.warp(block.timestamp + 20 minutes);

        uint256 remoteBalanceBefore = _remoteToken.balanceOf(i_user);
        console.log("Remote balance before bridge: %d", remoteBalanceBefore);

        vm.selectFork(_localFork);
        s_ccipLocalSimulatorFork.switchChainAndRouteMessage(_remoteFork);

        uint256 remoteBalanceAfter = _remoteToken.balanceOf(i_user);
        console.log("remoteBalanceAfter: ", remoteBalanceAfter);
        console.log("remoteBalanceBefore + _amountToBridge: ", remoteBalanceBefore + _amountToBridge);
        assertEq(remoteBalanceAfter, remoteBalanceBefore + _amountToBridge);

    }

    function testBridgeAllTokens() public {
        vm.selectFork(s_sepoliaFork);
        vm.deal(i_user, SEND_VALUE);

        vm.prank(i_user);
        Vault(payable(address(s_sepoliaVault))).deposit{value: SEND_VALUE}();
        assertEq(s_sepoliaToken.balanceOf(i_user), SEND_VALUE);

        bridgeTokens(
            SEND_VALUE,
            s_sepoliaFork,
            s_arbSepoliaFork,
            s_sepoliaNetwork,
            s_arbSepoliaNetwork,
            s_sepoliaToken,
            s_arbSepoliaToken
        );
        // bridge bacl
        vm.selectFork(s_arbSepoliaFork);
        vm.warp(block.timestamp + 20 minutes);
        bridgeTokens(
            s_arbSepoliaToken.balanceOf(i_user),
            s_arbSepoliaFork,
            s_sepoliaFork,
            s_arbSepoliaNetwork,
            s_sepoliaNetwork,
            s_arbSepoliaToken,
            s_sepoliaToken
        );


    }
    
}

