// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable, Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "@uniswap/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

/// @notice Montra coins expose the wallet that launched them.
interface ICreatorToken {
    function creator() external view returns (address);
}

/**
 * @title Swapline
 * @notice Buy and sell any coin launched on Montra, and the coin's creator earns from every swap made here.
 *
 *         Montra coins trade against HYPE in Uniswap v4 pools that share one hook, fee setting and tick spacing, so
 *         a coin's address is enough to find its pool. Swaps go straight through the v4 PoolManager (no other router
 *         is trusted). A router fee (`feeBps`, at most `MAX_FEE_BPS`) is taken in HYPE: from the input on a buy, from
 *         the output on a sell. `creatorShareBps` of it is credited to the coin's creator, read from the coin itself;
 *         the rest goes to the fee vault. Creators claim what they've earned whenever they like (`claim`), so a
 *         creator wallet that can't take HYPE never blocks anyone's swap.
 *
 *         `quoteBuy` / `quoteSell` run the same swap and revert with the result, for the site to show exact amounts.
 *         The owner can change the fee within its cap and the creator's share within its range, and nothing else;
 *         it can never move swaps' funds or creators' earnings.
 */
contract Swapline is IUnlockCallback, Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BPS = 10_000;
    uint16 public constant MAX_FEE_BPS = 100;
    uint16 public constant MIN_CREATOR_SHARE_BPS = 5_000;

    IPoolManager public immutable poolManager;
    address payable public immutable feeVault;
    // The pool settings Montra uses for every coin.
    IHooks public immutable hooks;
    uint24 public immutable poolFee;
    int24 public immutable tickSpacing;

    uint16 public feeBps;
    uint16 public creatorShareBps;

    /// @notice HYPE each creator can claim.
    mapping(address creator => uint256) public owed;
    /// @notice HYPE each creator has earned in all (claimed or not).
    mapping(address creator => uint256) public earned;
    /// @notice HYPE swapped through Swapline per coin (the HYPE side of each swap).
    mapping(address coin => uint256) public volume;
    uint256 public totalVolume;
    /// @notice Coins in the order they were first swapped here.
    address[] private _coins;
    uint256 public swapCount;

    event Swapped(
        address indexed user,
        address indexed coin,
        address indexed creator,
        bool buy,
        uint256 hypeAmount,
        uint256 coinAmount,
        uint256 fee,
        uint256 creatorCut
    );
    event Claimed(address indexed creator, uint256 amount);
    event SettingsSet(uint16 feeBps, uint16 creatorShareBps);

    error InvalidConfig();
    error QuoteResult(uint256 amountOut);
    error NotPoolManager();
    error ZeroAmount();
    error Expired();
    error Slippage(uint256 amountOut, uint256 minOut);
    error Overpaid(uint256 paid, uint256 budget);
    error NothingOwed();
    error TransferFailed();

    struct Job {
        address coin;
        bool buy;
        uint256 amountIn;
        address recipient;
        bool quoting;
    }

    constructor(
        address owner_,
        IPoolManager poolManager_,
        address payable feeVault_,
        IHooks hooks_,
        uint24 poolFee_,
        int24 tickSpacing_,
        uint16 feeBps_,
        uint16 creatorShareBps_
    ) Ownable(owner_) {
        if (address(poolManager_) == address(0) || feeVault_ == address(0) || tickSpacing_ <= 0) {
            revert InvalidConfig();
        }
        poolManager = poolManager_;
        feeVault = feeVault_;
        hooks = hooks_;
        poolFee = poolFee_;
        tickSpacing = tickSpacing_;
        _set(feeBps_, creatorShareBps_);
    }

    receive() external payable {
        // Only the PoolManager sends HYPE here (a sell's output, taken to the router before the fee comes off).
        if (msg.sender != address(poolManager)) revert TransferFailed();
    }

    // ------------------------------------------------------------------ swaps

    /// @notice Buys `coin` with the HYPE sent. The router fee comes off the HYPE first. Reverts below `minOut` tokens.
    function buy(address coin, uint256 minOut, uint256 deadline) external payable nonReentrant returns (uint256 out) {
        if (block.timestamp > deadline) revert Expired();
        if (msg.value == 0) revert ZeroAmount();
        uint256 fee = (msg.value * feeBps) / BPS;
        uint256 spend = msg.value - fee;
        (uint256 paid, uint256 got) =
            _swap(Job({coin: coin, buy: true, amountIn: spend, recipient: msg.sender, quoting: false}));
        // An exact-input swap only stops early if the pool runs out of liquidity: then the fee is charged on what the
        // pool took, and the rest of the HYPE goes back.
        if (paid < spend) fee = (paid * feeBps) / (BPS - feeBps);
        if (got < minOut) revert Slippage(got, minOut);
        uint256 cut = _takeFee(coin, fee);
        uint256 refund = msg.value - paid - fee;
        if (refund != 0) _sendHype(msg.sender, refund);
        _record(coin, paid + fee);
        emit Swapped(msg.sender, coin, _creatorOf(coin), true, paid + fee, got, fee, cut);
        return got;
    }

    /// @notice Sells `amountIn` of `coin` for HYPE (approve first). The router fee comes off the HYPE out.
    function sell(address coin, uint256 amountIn, uint256 minOut, uint256 deadline)
        external
        nonReentrant
        returns (uint256 out)
    {
        if (block.timestamp > deadline) revert Expired();
        if (amountIn == 0) revert ZeroAmount();
        IERC20(coin).safeTransferFrom(msg.sender, address(this), amountIn);
        (uint256 paid, uint256 got) =
            _swap(Job({coin: coin, buy: false, amountIn: amountIn, recipient: address(this), quoting: false}));
        if (paid < amountIn) IERC20(coin).safeTransfer(msg.sender, amountIn - paid);
        uint256 fee = (got * feeBps) / BPS;
        out = got - fee;
        if (out < minOut) revert Slippage(out, minOut);
        uint256 cut = _takeFee(coin, fee);
        _sendHype(msg.sender, out);
        _record(coin, got);
        emit Swapped(msg.sender, coin, _creatorOf(coin), false, out, paid, fee, cut);
    }

    /// @notice Tokens a buy of `hypeIn` would get right now. Always reverts with QuoteResult; call it with eth_call.
    function quoteBuy(address coin, uint256 hypeIn) external returns (uint256) {
        if (hypeIn == 0) revert ZeroAmount();
        _swap(
            Job({
                coin: coin,
                buy: true,
                amountIn: hypeIn - (hypeIn * feeBps) / BPS,
                recipient: address(this),
                quoting: true
            })
        );
        return 0; // unreachable
    }

    /// @notice HYPE (after the fee) a sell of `amountIn` would get right now. Always reverts with QuoteResult.
    function quoteSell(address coin, uint256 amountIn) external returns (uint256) {
        if (amountIn == 0) revert ZeroAmount();
        _swap(Job({coin: coin, buy: false, amountIn: amountIn, recipient: address(this), quoting: true}));
        return 0; // unreachable
    }

    // --------------------------------------------------------------- creators

    /// @notice Sends a creator everything they've earned. Anyone may call it for any creator.
    function claim(address creator) external nonReentrant returns (uint256 amount) {
        amount = owed[creator];
        if (amount == 0) revert NothingOwed();
        owed[creator] = 0;
        _sendHype(creator, amount);
        emit Claimed(creator, amount);
    }

    // ------------------------------------------------------------------ views

    /// @notice The Montra pool of `coin` (HYPE is currency0, the coin currency1).
    function keyFor(address coin) public view returns (PoolKey memory) {
        return PoolKey({
            currency0: Currency.wrap(address(0)),
            currency1: Currency.wrap(coin),
            fee: poolFee,
            tickSpacing: tickSpacing,
            hooks: hooks
        });
    }

    /// @notice The wallet that launched `coin`, or address(0) if it doesn't say.
    function creatorOf(address coin) external view returns (address) {
        return _creatorOf(coin);
    }

    function coinCount() external view returns (uint256) {
        return _coins.length;
    }

    /// @notice Coins swapped here, `limit` from `start` (in the order they were first swapped), with their volume.
    function coins(uint256 start, uint256 limit)
        external
        view
        returns (address[] memory list, uint256[] memory volumes)
    {
        uint256 end = start + limit > _coins.length ? _coins.length : start + limit;
        if (start >= end) return (list, volumes);
        list = new address[](end - start);
        volumes = new uint256[](end - start);
        for (uint256 i = start; i < end; ++i) {
            list[i - start] = _coins[i];
            volumes[i - start] = volume[_coins[i]];
        }
    }

    // ------------------------------------------------------------------ owner

    function setSettings(uint16 feeBps_, uint16 creatorShareBps_) external onlyOwner {
        _set(feeBps_, creatorShareBps_);
    }

    // --------------------------------------------------------------- v4 swap

    function _swap(Job memory job) private returns (uint256 paid, uint256 out) {
        if (job.coin == address(0)) revert InvalidConfig();
        return abi.decode(poolManager.unlock(abi.encode(job)), (uint256, uint256));
    }

    /// @inheritdoc IUnlockCallback
    function unlockCallback(bytes calldata data) external returns (bytes memory) {
        if (msg.sender != address(poolManager)) revert NotPoolManager();
        Job memory j = abi.decode(data, (Job));
        PoolKey memory key = keyFor(j.coin);
        // HYPE is currency0, so a buy swaps 0 -> 1.
        bool zeroForOne = j.buy;
        BalanceDelta delta = poolManager.swap(
            key,
            SwapParams({
                zeroForOne: zeroForOne,
                amountSpecified: -SafeCast.toInt256(j.amountIn),
                sqrtPriceLimitX96: zeroForOne ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1
            }),
            ""
        );
        (int128 inDelta, int128 outDelta) =
            zeroForOne ? (delta.amount0(), delta.amount1()) : (delta.amount1(), delta.amount0());
        // Signs are checked before each cast: negative is owed by the router, positive is owed to it.
        // forge-lint: disable-next-line(unsafe-typecast)
        uint256 paid = inDelta < 0 ? uint256(uint128(-inDelta)) : 0;
        // forge-lint: disable-next-line(unsafe-typecast)
        uint256 out = outDelta > 0 ? uint256(uint128(outDelta)) : 0;
        if (paid > j.amountIn) revert Overpaid(paid, j.amountIn);
        if (j.quoting) revert QuoteResult(j.buy ? out : out - (out * feeBps) / BPS);

        if (paid != 0) {
            if (zeroForOne) {
                poolManager.settle{value: paid}();
            } else {
                poolManager.sync(key.currency1);
                IERC20(j.coin).safeTransfer(address(poolManager), paid);
                poolManager.settle();
            }
        }
        if (out != 0) poolManager.take(zeroForOne ? key.currency1 : key.currency0, j.recipient, out);
        return abi.encode(paid, out);
    }

    // --------------------------------------------------------------- internal

    function _set(uint16 feeBps_, uint16 creatorShareBps_) private {
        if (feeBps_ > MAX_FEE_BPS || creatorShareBps_ < MIN_CREATOR_SHARE_BPS || creatorShareBps_ > BPS) {
            revert InvalidConfig();
        }
        feeBps = feeBps_;
        creatorShareBps = creatorShareBps_;
        emit SettingsSet(feeBps_, creatorShareBps_);
    }

    /// @dev Credits the creator's share and sends the rest to the vault. Returns the creator's share.
    function _takeFee(address coin, uint256 fee) private returns (uint256 cut) {
        if (fee == 0) return 0;
        address creator = _creatorOf(coin);
        if (creator != address(0)) {
            cut = (fee * creatorShareBps) / BPS;
            owed[creator] += cut;
            earned[creator] += cut;
        }
        if (fee - cut != 0) _sendHype(feeVault, fee - cut);
    }

    function _record(address coin, uint256 hype) private {
        if (volume[coin] == 0) _coins.push(coin);
        volume[coin] += hype;
        totalVolume += hype;
        ++swapCount;
    }

    function _creatorOf(address coin) private view returns (address) {
        if (coin.code.length == 0) return address(0);
        try ICreatorToken(coin).creator() returns (address c) {
            return c;
        } catch {
            return address(0);
        }
    }

    function _sendHype(address to, uint256 amount) private {
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}
