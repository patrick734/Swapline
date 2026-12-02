import type { Metadata } from "next";
import { Bullets, DocLayout, type DocSection } from "@/components/doc-layout";
import { ELYSIUM, SITE } from "@/config/site";
import { explorerAddress } from "@/lib/chain";

export const metadata: Metadata = { title: `Docs · ${SITE.brand.name}` };

function A({ address }: { address?: string }) {
  if (!address) return <span className="num text-[12px] text-dim">at launch</span>;
  return (
    <a href={explorerAddress(address)} target="_blank" rel="noreferrer" className="num break-all text-[12px] text-sea hover:underline">
      {address} ↗
    </a>
  );
}

export default function Docs() {
  const t = SITE.brand.ticker;
  const sections: DocSection[] = [
    {
      id: "what",
      title: "What Swapline does",
      body: (
        <p>
          Swapline lets you buy and sell any coin launched on Montra on Elysium (chain {ELYSIUM.id}), straight through the coin&apos;s Uniswap v4 pool. A small fee on each swap is shared
          with the wallet that launched the coin.
        </p>
      ),
    },
    {
      id: "swap",
      title: "Swapping",
      body: (
        <Bullets
          items={[
            <>Paste a coin&apos;s address, choose Buy or Sell and an amount. The site shows a live quote and the least you&apos;ll accept with your slippage setting.</>,
            <>Buying pays HYPE; selling asks you to approve the coin first, once per amount. Each swap has a 5-minute deadline.</>,
            <>Every swap pays the pool&apos;s own fee (set by Montra) plus Swapline&apos;s fee. New coins move fast; you can lose what you put in.</>,
          ]}
        />
      ),
    },
    {
      id: "creators",
      title: "Creators earn",
      body: (
        <p>
          Every Montra coin records the wallet that launched it. Swapline reads it on each swap and credits that wallet with a share of the fee (60% at launch, never less than half).
          Creators claim from the coin&apos;s page or the home page; anyone can press claim for them, and the HYPE always goes to the creator. Coins that don&apos;t name a creator can still be
          traded; then the whole fee goes to the fee vault.
        </p>
      ),
    },
    {
      id: "token",
      title: `Fees and $${t}`,
      body: <p>Swapline&apos;s fee is 0.5% at launch, capped at 1% in the contract. The part that isn&apos;t the creator&apos;s goes to the fee vault, which sends it only to the treasury. ${t} is Swapline&apos;s token on Montra.</p>,
    },
    {
      id: "contracts",
      title: "Contracts & addresses",
      body: (
        <div className="space-y-2">
          {[
            ["Swapline router", SITE.addresses.swapline],
            ["Fee vault", SITE.addresses.feeVault],
            [`$${t} token`, SITE.addresses.token],
          ].map(([k, v]) => (
            <div key={k} className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 border-b border-line pb-2">
              <span className="text-text">{k}</span>
              <A address={v || undefined} />
            </div>
          ))}
        </div>
      ),
    },
    {
      id: "devs",
      title: "For developers",
      body: (
        <p>
          Swap with <span className="num">buy(coin, minOut, deadline)</span> (send HYPE) and <span className="num">sell(coin, amountIn, minOut, deadline)</span>; quote with{" "}
          <span className="num">quoteBuy</span> / <span className="num">quoteSell</span>, which revert with <span className="num">QuoteResult(amountOut)</span>. Creator earnings:{" "}
          <span className="num">owed(creator)</span>, <span className="num">earned(creator)</span>, <span className="num">claim(creator)</span>. Event: <span className="num">Swapped</span>.
        </p>
      ),
    },
  ];
  return (
    <DocLayout
      label="Docs"
      title={`How ${SITE.brand.name} works`}
      summary={<p>Buy and sell any Montra coin through its v4 pool; a share of every swap&apos;s fee goes to the coin&apos;s creator.</p>}
      sections={sections}
    />
  );
}
