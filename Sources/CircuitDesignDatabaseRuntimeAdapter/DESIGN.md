# Circuit Database Runtime

## Purpose and Scope
Parent: [Package](../../DESIGN.md). No children. Own contribution, canonical
validated materialization and bounded exact reads of one structural Circuit facet.

## Responsibilities and Boundaries
Preserve schema-validated CoreSpice structural data. DesignDatabase owns
publication, authenticated admission, retention and snapshot leases. Schema owns
local IR references and scalar patch admission; CoreSpice owns model/simulation
semantics. There is no separate source-facet invalidation API or object-level
DesignDatabase projection in this supported profile.

## Related Designs
| Design | Relationship | Contract Used | Summary | Cautions |
|---|---|---|---|---|
| [Package](../../DESIGN.md) | parent | Host integration | Composes targets | Preserve supported IR profile |
| [Schema](../CircuitDesignDatabaseSchema/DESIGN.md) | depends on | Canonical state/pages/plan | Supplies structural data | Node/branch/instance references are IR-local |
| [Database](../../../../Foundation/DesignDatabase/DESIGN.md) | depends on | Exact revision and public Runtime scope | Owns persistence/lifetime | Public facade only |
| [CoreSpice](../../../../Products/CoreSpice/Sources/CoreSpiceIR/DESIGN.md) | depends on | Structural meanings | Consumed through schema | Storage is not simulation qualification |

## Architecture
```text
canonical structural plan -> public submit -> immutable candidate facet
snapshot -> live Runtime scope -> absence or bounded public page scan
    -> metadata/ordinal/byte/root/codec validation -> structural state
scalar source-artifact-changing patch -> new exact root; retained old root persists
```

## Contracts and Invariants
Facet absence is decided inside the public Runtime live-read scope; closed
snapshots refuse absent facets. Authenticated handles own new exact snapshot read
admission; no immediate revocation of an already open snapshot is added. Immutable
caller budget bounds pages, scan size and document bytes. Default bytes preserve
4,096 canonical 64-KiB pages; callers may choose another positive representable
limit. Declared and cumulative returned payload bytes are admitted before page
retention or document buffer reservation. Complete metadata, contiguous ordinals,
byte count, exact root and canonical decoding remain mandatory.

Publication and scalar replacement preserve local node/branch/instance identities,
references and unrelated values. A changed source artifact and effective scalar
patch publish a new immutable candidate; the old exact revision remains readable
when retained. This is not a new dependency invalidation or projection contract.
The persisted models, v1 binding, canonical encoding and CoreSpice semantics stay
under the [schema owner](../CircuitDesignDatabaseSchema/DESIGN.md).

## Runtime Flows
Public compile/submit validates canonical state before publication. Live read
scope owns absence or bounded assembly. Decoded immutable state can reconstruct
CoreSpice IR without retaining a backend view; caller owns snapshot/provider close.

## State, Ownership, and Lifecycle
Readers and budgets are immutable Sendable values, with operation-local pages,
byte counters and one assembly buffer. Runtime owns snapshot leases. Framework
row decoding precedes returned-page admission; private decoder allocation is not
claimed. Test container/read policy are actor-owned and scoped to one unique
SQLite directory; async cleanup precedes directory removal.

## Failure, Concurrency, and Constraints
Byte excess and corrupt/incomplete pages remain typed failures; no partial or
default circuit substitutes for failure. No target-dependent isolation is added.
This integration is host-only; Native SQLite evidence grants no WASM/Embedded,
waveform physics or simulation qualification.

## Verification and Change Impact
[Runtime tests](../../Tests/CircuitDesignDatabaseIntegrationTests/CircuitDatabaseRuntimeTests.swift)
own actual public SQLite closed-absence refusal, canonical publication/local IR
references, byte/integrity refusal, scalar source replacement, current own claim,
retained exact reopen and revoked new snapshot admission. Fixture framework
security is disabled; this does not qualify production security policy.
Existing schema/patch tests own vectors, ambient expression and scalar admission.
Changes require Host/Studio exact consumer checks, preserving current IR meanings.
