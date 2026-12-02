"use client";

import type { Address } from "viem";
import { useAccount, useReadContract } from "wagmi";
import { IS_LIVE } from "@/config/site";
import { swapline, useCoin, useNames } from "@/lib/coins";
import { explorerAddress } from "@/lib/chain";
import { amount as fmt, short } from "@/lib/format";
import { ClaimBox } from "./claim-box";
import { CoinArt } from "./coin-art";
import { Feed } from "./feed";
import { SwapBox } from "./swap-box";
import { Stat } from "./ui";

/** A coin's page: swap it, see its Swapline volume, and its creator's earnings. */
export function CoinView({ coin }: { coin: Address }) {
  const { address } = useAccount();
  const c = useCoin(coin);
  const vol = useReadContract({ ...swapline, functionName: "volume", args: [coin], query: { enabled: IS_LIVE, refetchInterval: 10_000 } }).data as bigint | undefined;
  const creatorName = useNames(c.creator ? [c.creator] : [])(c.creator ?? "");
  const mine = !!address && !!c.creator && address.toLowerCase() === c.creator.toLowerCase();
  return (
    <div className="space-y-4">
      <div className="panel p-4 sm:p-5">
        <div className="flex flex-wrap items-center gap-4">
          <CoinArt src={c.image} symbol={c.symbol} size={72} />
          <div className="min-w-0 flex-1">
            <span className="label">Swap</span>
            <h1 className="mt-1 break-words text-[24px] font-semibold tracking-tight sm:text-[32px]">
              {c.name ?? "…"} <span className="text-gold">{c.symbol ? `$${c.symbol}` : ""}</span>
            </h1>
            {c.description && <p className="mt-1 line-clamp-2 text-[13.5px] leading-relaxed text-soft">{c.description}</p>}
          </div>
        </div>
        <div className="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-3">
          <Stat label="Swapped here" accent="gold" value={fmt(vol ?? 0n)} sub="HYPE" />
          <Stat label="Creator" value={c.creator ? (creatorName ?? short(c.creator)) : c.loading ? "…" : "none"} sub={c.creator ? "earns from every swap here" : "this coin names no creator"} />
          <Stat label="Coin" accent="sea" value={short(coin)} sub={<a href={explorerAddress(coin)} target="_blank" rel="noreferrer" className="hover:text-sea">explorer ↗</a>} />
        </div>
      </div>
      <div className="grid gap-4 lg:grid-cols-[1fr_380px]">
        <div className="space-y-4">
          <Feed coin={coin} title={`Latest swaps of ${c.symbol ? `$${c.symbol}` : "this coin"}`} />
        </div>
        <div className="space-y-4">
          <div className="panel p-4 sm:p-5">
            <SwapBox coin={coin} symbol={c.symbol} decimals={c.decimals ?? 18} />
          </div>
          {c.creator && (
            <div className="panel p-4 sm:p-5">
              <span className="label">{mine ? "Your earnings from this coin's swaps" : "The creator's earnings"}</span>
              <div className="mt-3">
                <ClaimBox creator={c.creator} mine={mine} />
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
