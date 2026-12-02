"use client";

import { useQuery } from "@tanstack/react-query";
import Link from "next/link";
import { parseAbiItem, type Address } from "viem";
import { usePublicClient } from "wagmi";
import { ELYSIUM, IS_LIVE, SITE } from "@/config/site";
import { swapline, useNames, useTickers } from "@/lib/coins";
import { explorerTx } from "@/lib/chain";
import { amount as fmt, short } from "@/lib/format";
import { Section } from "./ui";

const swapped = parseAbiItem("event Swapped(address indexed user, address indexed coin, address indexed creator, bool buy, uint256 hypeAmount, uint256 coinAmount, uint256 fee, uint256 creatorCut)");

/** Recent swaps through Swapline (all coins, or one), read from the chain's logs. */
export function Feed({ coin, title = "Latest swaps", index }: { coin?: Address; title?: string; index?: string }) {
  const pc = usePublicClient({ chainId: ELYSIUM.id });
  const q = useQuery({
    queryKey: ["feed", coin],
    enabled: IS_LIVE && !!pc,
    refetchInterval: 12_000,
    queryFn: async () => {
      const head = await pc!.getBlockNumber();
      const from = head > BigInt(SITE.feedBlocks) ? head - BigInt(SITE.feedBlocks) : 0n;
      const start = from > BigInt(SITE.deployBlock) ? from : BigInt(SITE.deployBlock);
      const logs = await pc!.getLogs({ address: swapline.address, event: swapped, args: coin ? { coin } : undefined, fromBlock: start, toBlock: head });
      return logs.reverse().slice(0, 30);
    },
  });
  const logs = q.data ?? [];
  const ticker = useTickers(logs.map((l) => l.args.coin!));
  const name = useNames(logs.map((l) => l.args.user!));
  const body = !IS_LIVE ? (
    <p className="text-sm text-muted">Swaps show here once Swapline is live.</p>
  ) : q.isLoading ? (
    <p className="text-sm text-muted">Loading…</p>
  ) : !logs.length ? (
    <p className="text-sm text-muted">No swaps in the last few hours.</p>
  ) : (
    <div className="divide-y divide-line border border-line">
      {logs.map((l) => (
        <div key={`${l.transactionHash}-${l.logIndex}`} className="num grid grid-cols-[52px_1fr_auto] items-center gap-3 px-3.5 py-2.5 text-[12.5px]">
          <span className={l.args.buy ? "text-gold" : "text-sea"}>{l.args.buy ? "BUY" : "SELL"}</span>
          <span className="min-w-0 truncate text-muted">
            {name(l.args.user!) ?? short(l.args.user!)}{" "}
            {!coin && (
              <Link href={`/coin/${l.args.coin}`} className="text-text hover:text-gold">
                {ticker(l.args.coin!) ?? short(l.args.coin!)}
              </Link>
            )}
          </span>
          <a href={explorerTx(l.transactionHash!)} target="_blank" rel="noreferrer" className="text-right hover:text-sea">
            <b className="text-text">{fmt(l.args.hypeAmount!)}</b> <span className="text-muted">HYPE</span>
            {l.args.creatorCut! > 0n && <span className="block text-[10.5px] text-dim">creator +{fmt(l.args.creatorCut!, 18, 6)}</span>}
          </a>
        </div>
      ))}
    </div>
  );
  if (coin)
    return (
      <div className="panel p-4 sm:p-5">
        <span className="label">{title}</span>
        <div className="mt-2">{body}</div>
      </div>
    );
  return (
    <Section id="latest" index={index ?? "03"} title={title}>
      {body}
    </Section>
  );
}
