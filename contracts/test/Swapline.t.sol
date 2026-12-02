// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {PoolManager} from "@uniswap/v4-core/src/PoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {ModifyLiquidityParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {SwapFeeVault} from "../src/SwapFeeVault.sol";
import {Swapline} from "../src/Swapline.sol";

/// Like a Montra coin: an ERC-20 that names the wallet that launched it.
contract Coin is ERC20 {
    address public creator;

    constructor(address creator_) ERC20("Coin", "COIN") {
        creator = creator_;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract PlainCoin is ERC20 {
    constructor() ERC20("Plain", "PLN") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract Refuser {
    receive() external payable {
        revert("no");
    }
}

contract SwaplineTest is Test {
    uint160 constant SQRT_PRICE_1_1 = 79228162514264337593543950336;
    uint24 constant POOL_FEE = 20_000;
    int24 constant SPACING = 200;

    PoolManager manager;
    PoolModifyLiquidityTest lp;
    SwapFeeVault vault;
    Swapline router;
    Coin coin;
    address dev = makeAddr("dev");
    address user = makeAddr("user");
    address treasury = makeAddr("treasury");

    function setUp() public {
        manager = new PoolManager(address(this));
        lp = new PoolModifyLiquidityTest(manager);
        vault = new SwapFeeVault(address(this), treasury);
        router = new Swapline(
            address(this), manager, payable(address(vault)), IHooks(address(0)), POOL_FEE, SPACING, 50, 6000
        );
        coin = new Coin(dev);
        _pool(address(coin));
        vm.deal(user, 100 ether);
    }

    receive() external payable {}

    function _pool(address c) internal {
        PoolKey memory k = router.keyFor(c);
        manager.initialize(k, SQRT_PRICE_1_1);
        Coin(c).mint(address(this), 1e30);
        ERC20(c).approve(address(lp), type(uint256).max);
        vm.deal(address(this), 1e23);
        lp.modifyLiquidity{value: 2e22}(
            k,
            ModifyLiquidityParams({
                tickLower: -887_200, tickUpper: 887_200, liquidityDelta: SafeCast.toInt256(1e22), salt: 0
            }),
            ""
        );
    }

    function _quote(bytes memory call) internal returns (uint256 out) {
        (bool ok, bytes memory err) = address(router).call(call);
        require(!ok, "quote should revert");
        bytes4 sel;
        assembly {
            sel := mload(add(err, 32))
            out := mload(add(err, 36))
        }
        require(sel == Swapline.QuoteResult.selector, "unexpected quote error");
    }

    function test_buyPaysCreatorAndVault() public {
        uint256 quoted = _quote(abi.encodeCall(router.quoteBuy, (address(coin), 1 ether)));
        vm.prank(user);
        uint256 got = router.buy{value: 1 ether}(address(coin), quoted, block.timestamp);
        assertEq(got, quoted);
        assertEq(coin.balanceOf(user), got);
        // 0.5% fee = 0.005 HYPE: 60% to the creator (claimable), 40% to the vault.
        assertEq(router.owed(dev), 0.003 ether);
        assertEq(router.earned(dev), 0.003 ether);
        assertEq(address(vault).balance, 0.002 ether);
        assertEq(router.volume(address(coin)), 1 ether);
        assertEq(router.swapCount(), 1);
        assertEq(router.coinCount(), 1);
        (address[] memory list, uint256[] memory vols) = router.coins(0, 10);
        assertEq(list[0], address(coin));
        assertEq(vols[0], 1 ether);
        assertEq(address(router).balance, 0.003 ether); // only the creator's unclaimed share stays
        router.claim(dev); // anyone can push it to the creator
        assertEq(dev.balance, 0.003 ether);
        assertEq(address(router).balance, 0);
        vm.expectRevert(Swapline.NothingOwed.selector);
        router.claim(dev);
    }

    function test_sellFeeFromOutput() public {
        vm.prank(user);
        uint256 got = router.buy{value: 1 ether}(address(coin), 0, block.timestamp);
        uint256 quoted = _quote(abi.encodeCall(router.quoteSell, (address(coin), got)));
        vm.startPrank(user);
        coin.approve(address(router), got);
        uint256 before = user.balance;
        uint256 out = router.sell(address(coin), got, quoted, block.timestamp);
        vm.stopPrank();
        assertEq(out, quoted);
        assertEq(user.balance - before, out);
        assertEq(coin.balanceOf(user), 0);
        assertGt(router.owed(dev), 0.003 ether); // buy share + sell share
        assertEq(coin.balanceOf(address(router)), 0);
    }

    function test_coinWithoutCreatorStillSwaps_allFeeToVault() public {
        PlainCoin plain = new PlainCoin();
        PoolKey memory k = router.keyFor(address(plain));
        manager.initialize(k, SQRT_PRICE_1_1);
        plain.mint(address(this), 1e30);
        plain.approve(address(lp), type(uint256).max);
        lp.modifyLiquidity{value: 2e22}(
            k,
            ModifyLiquidityParams({
                tickLower: -887_200, tickUpper: 887_200, liquidityDelta: SafeCast.toInt256(1e22), salt: 0
            }),
            ""
        );
        vm.prank(user);
        router.buy{value: 1 ether}(address(plain), 0, block.timestamp);
        assertEq(address(vault).balance, 0.005 ether);
        assertEq(address(router).balance, 0);
    }

    function test_creatorThatRejectsHypeDoesNotBlockSwaps() public {
        Refuser r = new Refuser();
        Coin c2 = new Coin(address(r));
        _pool(address(c2));
        vm.prank(user);
        router.buy{value: 1 ether}(address(c2), 0, block.timestamp);
        assertEq(router.owed(address(r)), 0.003 ether);
        vm.expectRevert(Swapline.TransferFailed.selector);
        router.claim(address(r));
    }

    function test_reverts() public {
        vm.startPrank(user);
        vm.expectRevert(Swapline.Expired.selector);
        router.buy{value: 1 ether}(address(coin), 0, block.timestamp - 1);
        vm.expectRevert(Swapline.ZeroAmount.selector);
        router.buy(address(coin), 0, block.timestamp);
        vm.expectRevert(abi.encodeWithSelector(Swapline.Slippage.selector, _quoteNoPrank(), type(uint256).max));
        router.buy{value: 1 ether}(address(coin), type(uint256).max, block.timestamp);
        vm.stopPrank();
        vm.expectRevert(Swapline.NotPoolManager.selector);
        router.unlockCallback("");
        vm.expectRevert(Swapline.TransferFailed.selector);
        payable(address(router)).transfer(1);
    }

    function _quoteNoPrank() internal returns (uint256) {
        vm.stopPrank();
        uint256 q = _quote(abi.encodeCall(router.quoteBuy, (address(coin), 1 ether)));
        vm.startPrank(user);
        return q;
    }

    function test_settings() public {
        vm.expectRevert(Swapline.InvalidConfig.selector);
        router.setSettings(101, 6000);
        vm.expectRevert(Swapline.InvalidConfig.selector);
        router.setSettings(50, 4999);
        vm.prank(user);
        vm.expectRevert();
        router.setSettings(0, 10_000);
        router.setSettings(0, 10_000);
        vm.prank(user);
        router.buy{value: 1 ether}(address(coin), 0, block.timestamp);
        assertEq(router.owed(dev), 0);
        assertEq(address(vault).balance, 0);
    }

    /// Buy then sell any amount: the HYPE adds up exactly, and the router keeps only what creators can claim.
    function testFuzz_roundTripAddsUp(uint96 raw) public {
        uint256 amt = bound(raw, 1e9, 50 ether);
        vm.deal(user, amt);
        vm.prank(user);
        uint256 got = router.buy{value: amt}(address(coin), 0, block.timestamp);
        vm.startPrank(user);
        coin.approve(address(router), got);
        uint256 back = router.sell(address(coin), got, 0, block.timestamp);
        vm.stopPrank();
        assertEq(user.balance, back);
        assertLt(back, amt); // the pool fee and the router fee are paid
        assertEq(address(router).balance, router.owed(dev));
        assertEq(coin.balanceOf(address(router)), 0);
    }
}
