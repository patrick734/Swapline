"use client";

import { useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { BaseError, ContractFunctionRevertedError, type Address, type PublicClient } from "viem";
import { usePublicClient } from "wagmi";
import { ELYSIUM, IS_LIVE } from "@/config/site";
import { swapline } from "./coins";

/** Runs the router's quote (which always reverts with the answer) and reads the amount from the revert. */
export async function quote(pc: PublicClient, coin: Address, buy: boolean, amountIn: bigint): Promise<bigint> {
  try {
    await pc.simulateContract({ ...swapline, functionName: buy ? "quoteBuy" : "quoteSell", args: [coin, amountIn] });
  } catch (e) {
    const r = e instanceof BaseError ? (e.walk((x) => x instanceof ContractFunctionRevertedError) as ContractFunctionRevertedError | null) : null;
    if (r?.data?.errorName === "QuoteResult") return r.data.args?.[0] as bigint;
    throw e;
  }
  throw new Error("No quote");
}

/** Waits until `value` has stopped changing for `ms`. */
export function useDebounced<T>(value: T, ms = 350) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

/** A live quote for buying (HYPE in) or selling (coin in), refreshed every few seconds. */
export function useQuote(coin: Address | undefined, buy: boolean, amountIn: bigint) {
  const pc = usePublicClient({ chainId: ELYSIUM.id });
  const amt = useDebounced(amountIn);
  return useQuery({
    queryKey: ["quote", coin, buy, String(amt)],
    enabled: IS_LIVE && !!coin && !!pc && amt > 0n,
    refetchInterval: 8_000,
    retry: false,
    queryFn: () => quote(pc!, coin!, buy, amt),
  });
}

export const withSlippage = (amount: bigint, pct: number) => (amount * BigInt(Math.round((100 - pct) * 100))) / 10_000n;
