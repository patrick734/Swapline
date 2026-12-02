"use client";

import { SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";
import { Section } from "./ui";

/** What the contracts guarantee, and every address worth checking. */
export function Contracts() {
  const a = SITE.addresses;
  const rows: [string, string][] = [
    ["Swapline router", a.swapline],
    ["Fee vault", a.feeVault],
    ["$" + SITE.brand.ticker + " token", a.token],
  ];
  const rules = [
    "Swaps go straight through each coin's Montra pool on the Uniswap v4 PoolManager; no other router is trusted, and nothing stays in Swapline between swaps.",
    "Every swap has a slippage limit and a deadline you set: if the price moves more than you allowed, the swap doesn't happen.",
    "Swapline's fee (0.5% at launch, never more than 1%) comes in HYPE: from what you pay on a buy, from what you get on a sell. On top of it, the pool charges its own fee.",
    "At least half of Swapline's fee (60% at launch) is credited to the coin's creator, read from the coin itself. Creators claim it whenever they like; the rest goes to the fee vault.",
    "The team can change the fee within its cap and the creator's share within its range, nothing else; it can never touch swaps or creators' earnings.",
  ];
  return (
    <Section id="contracts" index="05" title="Contracts & guarantees">
      <div className="grid gap-5 lg:grid-cols-2">
        <ul className="space-y-2 text-[13.5px] leading-relaxed text-soft">
          {rules.map((r) => (
            <li key={r} className="flex gap-2.5">
              <span className="num text-gold">›</span>
              {r}
            </li>
          ))}
        </ul>
        <div className="divide-y divide-line self-start border border-line">
          {rows.map(([label, addr]) => (
            <div key={label} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 px-3.5 py-2.5">
              <span className="text-[13px] text-soft">{label}</span>
              {addr ? (
                <a href={explorerAddress(addr)} target="_blank" rel="noreferrer" className="num break-all text-[11.5px] text-sea hover:underline">
                  {addr} ↗
                </a>
              ) : (
                <span className="num text-[11.5px] text-dim">at launch</span>
              )}
            </div>
          ))}
        </div>
      </div>
    </Section>
  );
}
