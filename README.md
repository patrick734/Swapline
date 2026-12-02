# Swapline ($SWAP)

Swap any coin launched on Montra on **Elysium mainnet** (chain 99901), and the coin's creator earns a share of every
swap. Swaps go straight through the coin's Uniswap v4 pool.

| Folder | What's in it |
|---|---|
| `contracts/` | Foundry: `Swapline` (router), `SwapFeeVault`, tests (incl. a fuzz round-trip and a fork test on live Montra pools), deploy and verify scripts |
| `web/` | Next.js site: open any coin, swap box with live quotes and slippage, most traded, latest swaps, creator earnings and claim, docs |
| `brand/` | Token image, X profile picture and banner |

## The router

- **Finding the pool.** Montra pools all pair HYPE (currency0) with the coin, using Montra's hook, dynamic fee and tick
  spacing 200. These are set once at deploy, so `keyFor(coin)` finds any coin's pool from its address alone.
- **Swapping.** `buy(coin, minOut, deadline)` (send HYPE) and `sell(coin, amountIn, minOut, deadline)` (approve
  first) settle straight with the v4 PoolManager: unlock, swap, settle, take. No other router is trusted, and a swap that
  would give less than `minOut` reverts.
- **The fee.** Swapline's fee (`feeBps`, 0.5% at launch, capped at 1%) is taken in HYPE: from the input on a buy, from
  the output on a sell.
  - `creatorShareBps` of it (60% at launch, never below 50%) is credited to the coin's `creator()`.
  - The rest goes to the fee vault.
  - Creators `claim` whenever they like, and anyone can trigger a claim, which always pays the creator. So a creator
    wallet that can't receive HYPE never blocks a swap.
  - Coins without a creator still trade, with the whole fee going to the vault.
- **Quotes.** `quoteBuy` / `quoteSell` run the same swap and revert with `QuoteResult(amountOut)`.
- **Records.** `volume(coin)`, `coins(start, limit)`, `totalVolume` and `swapCount` record activity, and every swap
  emits `Swapped`.
- **Owner:** can change the fee within its cap and the creator share within its range, nothing else.

## Tests

```bash
cd contracts && npm install && forge test        # 7 tests incl. a fuzz round trip (HYPE adds up; the router keeps only creators' earnings)
ELYSIUM_RPC_URL=https://rpc.elysium.kinetiq.xyz forge test --match-contract SwaplineFork -vv   # buys and sells real $ROOM and $TIP
cd ../web && npm install && npm run typecheck && npm run build
```

On the fork, buying $ROOM with 1 HYPE and selling it straight back returned 0.93 HYPE. The difference is the Montra
pool's own fee plus Swapline's 0.5%, each way.

The site was also tested end to end on a fork of Elysium with $ROOM:
- buy 1 HYPE, with the quote matching the fill;
- sell half;
- the swaps feed updating, with the creator's cut on each swap;
- $ROOM's real creator claiming 0.0044 HYPE;
- "most traded" updating;
- a non-Montra address shown as having no pool.

## Launch runbook

1. **Deploy** from a fresh wallet: `forge script script/Deploy.s.sol --rpc-url https://rpc.elysium.kinetiq.xyz --broadcast --account <keystore>`.
   Optional env: `OWNER`, `TREASURY`, `FEE_BPS`, `CREATOR_SHARE_BPS`. The pool settings default to Montra's.
2. **Verify**: `OWNER=0x… ./script/verify.sh <vault> <swapline>`.
3. **Fill in `web/src/config/site.ts`** (`swapline`, `feeVault`, `deployBlock`) and put the site on Vercel (root `web`).
4. **Before launching $SWAP**: `python3 tools/launch-check.py bots` from the Flip repo; afterwards its `report` command.
5. **After $SWAP launches**: set `addresses.token`. Its own swap page is then `/coin/<token>`.
