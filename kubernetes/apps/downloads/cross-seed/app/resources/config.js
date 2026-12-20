// Prowlarr indexer IDs to look for cross-seeds on
const indexers = {
  c411: 174,
  v3x: 242,
};

module.exports = {
  torznab: Object.values(indexers).map(
    (id) =>
      `http://prowlarr.downloads.svc.cluster.local/${id}/api?apikey=${process.env.PROWLARR_API_KEY}`,
  ),
  // No credentials: qBittorrent whitelists the pod CIDR (AuthSubnetWhitelist)
  torrentClients: ["qbittorrent:http://qbittorrent.downloads.svc.cluster.local:8080"],
  useClientTorrents: true,
  port: 2468,

  action: "inject",
  // Must stay on the same NFS export as the downloads for hardlinks to work
  linkDirs: ["/media/Downloads/qbittorrent/cross-seed"],
  linkType: "hardlink",
  linkCategory: "cross-seed",
  duplicateCategories: false,

  // Trackers rename releases (Koh-Lanta.S34 vs Koh.Lanta.S34): match on content, not names
  matchMode: "flexible",
  skipRecheck: true,
  includeSingleEpisodes: true,
  includeNonVideos: true,
  seasonFromEpisodes: 1,

  // Do not blocklist the target tracker: blockList also applies to the candidates found on it
  blockList: [],

  delay: 30,
  searchLimit: 400,
  searchCadence: "1 day",
  rssCadence: "30 minutes",
  excludeRecentSearch: "30 days",
  excludeOlder: "90 days",
  searchTimeout: "2 minutes",
  snatchTimeout: "30 seconds",
};
