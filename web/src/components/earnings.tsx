"use client";

import { useAccount } from "wagmi";
import { IS_LIVE } from "@/config/site";
import { ClaimBox } from "./claim-box";
import { Section } from "./ui";

/** For coin creators: what Swapline has earned you, across all your coins. */
export function Earnings() {
  const { address } = useAccount();
  return (
    <Section id="creators" index="04" title="For coin creators">
      <div className="grid gap-5 lg:grid-cols-2">
        <p className="text-[14px] leading-relaxed text-soft">
          If you launched a coin on Montra, you earn a share of the fee on every swap of it made through Swapline, automatically: the router reads your wallet from the coin itself.
          There&apos;s nothing to sign up for. Share your coin&apos;s Swapline link so your community trades here.
        </p>
        <div className="border border-line bg-panel-2/40 p-3.5">
          {!IS_LIVE ? (
            <p className="text-sm text-muted">Earnings show here once Swapline is live.</p>
          ) : !address ? (
            <p className="text-sm text-muted">Connect the wallet you launched with to see your earnings.</p>
          ) : (
            <ClaimBox creator={address} mine />
          )}
        </div>
      </div>
    </Section>
  );
}
