import { Contracts } from "@/components/contracts";
import { Earnings } from "@/components/earnings";
import { Feed } from "@/components/feed";
import { Footer } from "@/components/footer";
import { Header } from "@/components/header";
import { Lookup } from "@/components/lookup";
import { Top } from "@/components/top";

export default function Home() {
  return (
    <div id="top">
      <Header />
      <main className="mx-auto max-w-[1240px] space-y-4 px-4 pb-16 sm:px-6">
        <div className="py-8 sm:py-12">
          <span className="label !text-sea">Swaps on Elysium mainnet</span>
          <h1 className="mt-3 max-w-[900px] text-[32px] font-semibold leading-[1.08] tracking-tight sm:text-[48px]">
            Swap any coin. <span className="text-gold">Its creator earns.</span>
          </h1>
          <p className="mt-4 max-w-[700px] text-[15px] leading-relaxed text-soft">
            Buy and sell any coin launched on Montra, straight through its Uniswap v4 pool. A small fee on each swap is shared with the wallet that launched the coin, so teams earn
            when their community trades here.
          </p>
        </div>
        <Lookup />
        <Top />
        <Feed index="03" />
        <Earnings />
        <Contracts />
      </main>
      <Footer />
    </div>
  );
}
