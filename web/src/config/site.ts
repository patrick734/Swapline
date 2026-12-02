/**
 * Every setting for the Swapline site lives here. Until the router's address is set, the site shows its pre-launch state.
 */

export const SITE = {
  brand: {
    name: "Swapline",
    ticker: "SWAP",
    tagline: "Swap any Montra coin on Elysium, and the coin's creator earns a share of every swap. Straight through the Uniswap v4 pool.",
  },

  /** On-chain addresses on Elysium mainnet (chain 99901). Empty = not deployed yet. */
  addresses: {
    swapline: "0xf36828d7A2f25aDCdfeB08CE29141Df5FA728652" as `0x${string}` | "",
    feeVault: "0x109520880F59e7768B174e77286F42c0673EBD66" as `0x${string}` | "",
    /** The $SWAP token, once launched on Montra. */
    token: "0xb3ff1cba0aba03db3e6ba8f773d280d4370e182e" as `0x${string}` | "",
  },
  /** Block the router was deployed at (for reading its swap history). */
  deployBlock: 15447228,

  /** ElyNames on Elysium, for showing names next to wallets. */
  elyNames: {
    resolver: "0xa4E247B5ACE7c8dCD0215018B296e6FBE2AD0B25" as `0x${string}`,
    reverse: "0xCa82F7456C08E7412F5F861D1eBA488428D9f283" as `0x${string}`,
  },

  /** How ipfs:// links (coin metadata and images) are fetched. */
  ipfsGateway: "https://ipfs.io/ipfs/",
  /** Quick picks for a buy, in HYPE, and for a sell, as a share of what you hold. */
  buyAmounts: ["0.1", "0.5", "1", "5"],
  sellShares: [25, 50, 100],
  /** Slippage choices, in percent; the default is the second. */
  slippages: [1, 3, 5, 10],
  /** How long a signed swap stays valid, in seconds. */
  deadlineSeconds: 300,
  /** How many traded coins the "most traded" list reads, and how many blocks back the live feed looks. */
  coinsSize: 300,
  feedBlocks: 40_000,

  links: {
    /** The site's own address: share cards and links on X point here. NEXT_PUBLIC_SITE_URL overrides it. */
    site: process.env.NEXT_PUBLIC_SITE_URL || "https://swapline.example",
    montraTrade: "https://montramarkets.xyz",
    x: "",
    telegram: "",
  },
} as const;

/** Elysium mainnet (Kinetiq's Hyperliquid L2). */
export const ELYSIUM = {
  id: 99901,
  name: "Elysium",
  rpc: process.env.NEXT_PUBLIC_ELYSIUM_RPC_URL || "https://rpc.elysium.kinetiq.xyz",
  explorer: "https://elysium.kinetiq.xyz/explorer",
  multicall3: "0xcA11bde05977b3631167028862bE2a173976CA11" as `0x${string}`,
} as const;

/** Live once the router is set. */
export const IS_LIVE = Boolean(SITE.addresses.swapline);
