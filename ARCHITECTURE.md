# Architecture

```text
App (SwiftUI) ── downloads, validates and compiles lists ──► App Group
                                                              │  immutable .swdb files
Widgets, Shortcuts ── pause.json ────────────────────────────►│
                                                              ▼
Apps ─► system DNS ─► PacketTunnel ─► FilterEngine ─► null answer
                                                 └──► network or chosen resolver
```

## Modules

| Module | Task | Linux |
| --- | --- | --- |
| `SharedModels` | Value types shared by all targets | Yes |
| `FilteringCore` | Parsing, hostname normalization, database, matching | Yes |
| `DNSCore` | DNS messages, IP/UDP/TCP packets, resolvers, pipeline | Yes, except the Network framework transports |
| `HTTPTransfer` | HTTPS requests with a size limit and safe redirects | Yes |
| `Storage` | App Group files, settings, counters, activity log | Yes |
| `FilterListManager` | Downloads, validation, generations, rollback | Yes |
| `Diagnostics` | Report without personal data | Yes |
| `Extensions/PacketTunnel` | The NetworkExtension target | No |
| `Extensions/Widgets`, `App`, `Shared` | Interface and intents | No |

There are no third-party dependencies.

## Categories

`FilterListCatalog` assigns every built-in list to one `FilterCategory`. A category is on when at least one of its lists is on. Turning it off compiles the stored lists again without a download and remembers which lists were on. Turning it on restores those lists, or the recommended one, and uses stored rules without a download. Restoring a previous version also restores its list choices.

## Blocking check

`BlockingCheck` asks the system resolver for a random subdomain of a domain that the active rules block, and for `www.apple.com`. The random name avoids a cached answer. Blocking works when only the first one gets a null answer and the tunnel confirms that it stopped that name itself, so a filter elsewhere on the network cannot pass the test. The tunnel remembers this in memory for a minute and does not count or log it.

## Filter database

A `.swdb` file is a memory-mapped hash table. The hash runs over the domain from right to left, so one pass gives the hash of every parent domain. A match compares the full text, so hash collisions cannot block a wrong domain. The file is immutable and has a checksum. File-backed pages are clean, so iOS can drop them under memory pressure.

Order of precedence:

1. Your rules; the most specific domain wins, and allow wins a tie.
2. Essential exceptions: only `captive.apple.com`, for Wi-Fi login pages.
3. Lists: important allow, important block, allow, block.

## List updates

Download (HTTPS only, 32 MB limit, ETag) → validate → store → compile → open and verify → switch one pointer file. A failure at any step leaves the active generation in place. All enabled lists together may hold 2,000,000 rules. From the first list that does not fit, lists are left out and reported, and an update that does not fit keeps the stored version. Four generations are kept. If the active file is damaged, the extension opens the newest one that works. A restored version stays until the user chooses "Update now". Removing a list first saves the settings, which also record that its file must be deleted, then activates a version without the list, then deletes the file. A file is deleted only after such an explicit removal, never because the settings do not mention it. While the settings cannot be read, the active version stays as it is; the next change by the user writes new settings. The generation index records which lists were chosen when the active version was compiled or restored. When the app opens and the settings differ from that record, or the latest version is damaged, it compiles again. A restored version is therefore not undone. The app then always asks the tunnel to load the rules again.

## DNS handling

- Queries over UDP and TCP, IPv4 and IPv6. Retransmits of a pending query are dropped. The small TCP server in the tunnel resends unacknowledged answers after 1, 3 and 7 seconds. New bytes or an acknowledgment restart that schedule; without either, the connection closes after about 15 seconds. The next packet after 30 idle seconds closes an idle connection. At most 32 connections are open.
- A blocked `A` or `AAAA` query gets `0.0.0.0` or `::`. Other blocked types get an answer without records.
- Every answer from a resolver must match the question. Only an error that is a bare header may leave the question out. Bytes in a name that are not visible ASCII, and dots inside a label, are written as a backslash and two capital letters, so a rule never takes a dot inside a label for a boundary. The `*` of a wildcard rule matches any byte, also these. CNAME inspection follows the chain from the question.
- `SERVFAIL` and `REFUSED` count as a failure: the next server is tried, then the network when that fallback is on. Without the fallback, a dead custom server means no answers; the app then says that the server does not answer.
- With the default setting, queries go to the resolvers of the current network. This keeps captive portals, local names and DNS64/NAT64 working.
- With a custom resolver, its own hostname, `ipv4only.arpa` and `captive.apple.com` still go to the network. That prevents a loop and keeps NAT64 discovery and the login page check working. Other names of a login portal go to the custom resolver, so some portals need a pause or the network fallback.
- A query that is waiting while the resolver settings change moves to the new resolver. `ExchangeGate` stops the lookups of the old resolver and lets it start no new ones. A lookup that is being handed to the connection at the moment of the change can still go to the old resolver.
- TLS keeps one connection open for many queries. QUIC opens one connection per query, because a multiplexed `NWConnectionGroup` starts at stream 4 and common servers wait for stream 0 first.
- `_dns.resolver.arpa` gets an empty answer, so iOS does not move to the encrypted server of the network and bypass the filter.
- Sockets of the extension do not enter its own tunnel, and upstream addresses are never routed into it.

## Tunnel states

`TunnelConnector` is the only place that applies network settings. It handles one change at a time, so an old network can never overwrite a new one. With the default setting and no resolver on the network, the tunnel captures no DNS and tries again: the app then shows that nothing is filtered. With a custom resolver the tunnel keeps capturing DNS, also when that resolver does not answer. `TunnelStatusReporter` turns the applied settings, the pause and the resolver health into the status that the app and widgets show.

## Pause

A pause is a start and end time in a file. The extension compares the clock with it on every query, so protection returns without any background task, also after a restart. During a pause nothing is filtered, counted or logged.

## Other VPNs

iOS disables this app's profile when the user starts another VPN. The app reports that and never enables itself again without a tap.

Every `NETunnelProviderManager.loadAllFromPreferences()` call creates managers that each post `NEVPNStatusDidChange` ([Apple forum](https://developer.apple.com/forums/thread/667802)). Loading again on every notification would grow without bound. `TunnelClient` therefore keeps one manager, reloads only that one, and does so at most once per second.
