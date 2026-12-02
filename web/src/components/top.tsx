"use client";

import Link from "next/link";
import type { Address } from "viem";
import { useReadContract } from "wagmi";
import { IS_LIVE, SITE } from "@/config/site";
import { swapline, useTickers } from "@/lib/coins";
import { amount as fmt, short } from "@/lib/format";
import { Section, Stat } from "./ui";

/** Totals, and the coins with the most HYPE swapped through Swapline. */
export function Top() {
  const q = { enabled: IS_LIVE, refetchInterval: 15_000 };
  const count = useReadContract({ ...swapline, functionName: "coinCount", query: q }).data as bigint | undefined;
  const total = useReadContract({ ...swapline, functionName: "totalVolume", query: q }).data as bigint | undefined;
  const swaps = useReadContract({ ...swapline, functionName: "swapCount", query: q }).data as bigint | undefined;
  const n = Number(count ?? 0n);
  const start = Math.max(0, n - SITE.coinsSize);
  const page = useReadContract({ ...swapline, functionName: "coins", args: [BigInt(start), BigInt(SITE.coinsSize)], query: { ...q, enabled: IS_LIVE && n > 0 } }).data as
    | readonly [readonly Address[], readonly bigint[]]
    | undefined;
  const rows = (page?.[0] ?? []).map((c, i) => ({ coin: c, v: page![1][i] })).sort((a, b) => (b.v > a.v ? 1 : -1)).slice(0, 12);
  const ticker = useTickers(rows.map((r) => r.coin));
  return (
    <Section id="traded" index="02" title="Most traded here">
      {!IS_LIVE ? (
        <p className="text-sm text-muted">Traded coins show here once Swapline is live.</p>
      ) : (
        <div className="space-y-3">
          <div className="grid grid-cols-3 gap-2.5">
            <Stat label="Swapped" accent="gold" value={fmt(total ?? 0n)} sub="HYPE" />
            <Stat label="Swaps" value={String(swaps ?? 0n)} />
            <Stat label="Coins" accent="sea" value={String(count ?? 0n)} />
          </div>
          {rows.length ? (
            <div className="grid gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
              {rows.map(({ coin, v }) => (
                <Link key={coin} href={`/coin/${coin}`} className="panel flex items-center justify-between gap-3 p-3.5 hover:border-line-2 hover:bg-panel-2">
                  <span className="truncate text-[15px] font-semibold text-text">{ticker(coin) ?? short(coin)}</span>
                  <span className="num text-[13px] text-gold">{fmt(v)} HYPE</span>
                </Link>
              ))}
            </div>
          ) : (
            <p className="text-sm text-muted">No swaps yet. Open a coin above.</p>
          )}
        </div>
      )}
    </Section>
  );
}
