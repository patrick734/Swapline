// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {SwapFeeVault} from "../src/SwapFeeVault.sol";
import {Swapline} from "../src/Swapline.sol";

/// Buys and sells real Montra coins on a fork of Elysium. Skipped unless ELYSIUM_RPC_URL is set.
///   ELYSIUM_RPC_URL=https://rpc.elysium.kinetiq.xyz forge test --match-contract SwaplineFork -vv
contract SwaplineForkTest is Test {
    IPoolManager constant PM = IPoolManager(0xE2e105d3F7209A9DA11f83cCf3E7398a753823F1);
    IHooks constant MONTRA_HOOK = IHooks(0x6b1216A40B65c83e9c9e18a562C446697B8cf8EC);
    address constant ROOM = 0x431387f7f22370553B15cC561cD325CFd0b70ac1;
    address constant ROOM_CREATOR = 0xB08Abe37b9Dd68cc6916061f05b8e75C4c5B5f31;
    address constant TIP = 0x271fCb3Cd78139B759604dA0e550f6b8a0180131;

    Swapline router;
    SwapFeeVault vault;

    function setUp() public {
        string memory url = vm.envOr("ELYSIUM_RPC_URL", string(""));
        if (bytes(url).length == 0) vm.skip(true);
        vm.createSelectFork(url);
        vault = new SwapFeeVault(address(this), address(this));
        router = new Swapline(address(this), PM, payable(address(vault)), MONTRA_HOOK, 8388608, 200, 50, 6000);
    }

    function _quote(bytes memory call) internal returns (uint256 out) {
        (bool ok, bytes memory err) = address(router).call(call);
        require(!ok, "quote should revert");
        assembly {
            out := mload(add(err, 36))
        }
    }

    function _roundTrip(address coin, uint256 hypeIn) internal returns (uint256 got, uint256 back) {
        address fan = makeAddr("fan");
        vm.deal(fan, hypeIn);
        uint256 q = _quote(abi.encodeCall(router.quoteBuy, (coin, hypeIn)));
        vm.prank(fan);
        got = router.buy{value: hypeIn}(coin, (q * 99) / 100, block.timestamp);
        assertEq(got, q);
        assertEq(IERC20(coin).balanceOf(fan), got);
        uint256 qs = _quote(abi.encodeCall(router.quoteSell, (coin, got)));
        vm.startPrank(fan);
        IERC20(coin).approve(address(router), got);
        back = router.sell(coin, got, (qs * 99) / 100, block.timestamp);
        vm.stopPrank();
        assertEq(back, qs);
        assertEq(fan.balance, back);
        emit log_named_decimal_uint("tokens bought", got, 18);
        emit log_named_decimal_uint("HYPE back after selling them", back, 18);
    }

    function test_roundTripOnRealMontraPools() public {
        _roundTrip(ROOM, 1 ether);
        assertGt(router.owed(ROOM_CREATOR), 0);
        emit log_named_decimal_uint("ROOM creator earned", router.earned(ROOM_CREATOR), 18);
        _roundTrip(TIP, 0.3 ether);
        assertEq(address(router).balance, router.owed(ROOM_CREATOR) + router.owed(router.creatorOf(TIP)));
    }
}
