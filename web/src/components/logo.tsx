import { SITE } from "@/config/site";

/** The Swapline mark: two arrows swapping places, green (buy) over violet (sell). Drawn on a 64 grid. */
export const UP = "M14 24h32m0 0-9-9m9 9-9 9";
export const DOWN = "M50 42H18m0 0 9-9m-9 9 9 9";

export function LogoMark({ size = 32, glow = false }: { size?: number; glow?: boolean }) {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-hidden="true" style={glow ? { filter: "drop-shadow(0 0 10px rgba(74,222,128,0.45))" } : undefined}>
      <path d={UP} stroke="#4ADE80" strokeWidth="5" strokeLinecap="round" strokeLinejoin="round" />
      <path d={DOWN} stroke="#A78BFA" strokeWidth="5" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

/** The brand name as a logo: "Swap" in green + "line". */
export function Wordmark({ className = "" }: { className?: string }) {
  const name = SITE.brand.name;
  return (
    <span className={`font-semibold tracking-tight ${className}`}>
      <span className="text-gold">{name.slice(0, 4)}</span>
      {name.slice(4)}
    </span>
  );
}
