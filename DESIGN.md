# Circuit DesignDatabase Integration

## Purpose and Scope

Host-only circuit structural state and immutable mutation integration.
Parent: [LSI](../../DESIGN.md). Children are
[Schema](Sources/CircuitDesignDatabaseSchema/DESIGN.md) and
[Runtime](Sources/CircuitDesignDatabaseRuntimeAdapter/DESIGN.md).

## Responsibilities and Boundaries

Schema projection owns lossless supported CoreSpice parameter values, canonical
payload validation and scalar numeric patch admission. CoreSpice owns waveform
interpretation; DesignDatabase owns persistence and publication. No vector patch
API, solver, PWL shape validation or qualification policy is introduced.

## Related Designs

| Design | Relationship | Contract Used | Summary | Cautions |
|---|---|---|---|---|
| [Schema](Sources/CircuitDesignDatabaseSchema/DESIGN.md) | child | State and scalar patch | Parameter admission | Preserve value kind |
| [Runtime](Sources/CircuitDesignDatabaseRuntimeAdapter/DESIGN.md) | child | Exact publication/read | SQLite-backed lifecycle | Preserve single structural facet |
| [CoreSpice IR](../../Products/CoreSpice/Sources/CoreSpiceIR/DESIGN.md) | depends on | Ordered realVector | Domain parameter authority | Exact revision is owned by Package.swift |
| [DesignDatabase](../../Foundation/DesignDatabase/DESIGN.md) | depends on | Exact candidate publication | Storage authority | Payload framing and binding remain v1 |

## Architecture

```text
CoreSpice parameters -> schema projection -> canonical circuit state
    -> scalar patch admission -> immutable state -> existing runtime adapter
```

## Contracts and Invariants

The existing v1 payload framing and database binding remain unchanged. The
parameter value union adds finite ordered real vectors admitted from verified
CoreSpice commit `8fbcee58575b37a01795e11110731cfc16566520`. Exact dependency
identity is owned by [Package.swift](Package.swift). Supported values are retained
without scalar coercion; failures remain typed.

## Verification and Change Impact

The package manifest consumes the [CoreSpice host deployment contract](../../Products/CoreSpice/DESIGN.md#responsibilities-and-boundaries) through its exact dependency closure. Changes to that contract require resolution and affected host-product verification.

Schema and parameter patch tests exercise the actual projection, canonical codec,
public applier and failures. Existing runtime tests own immutable publication.
Xcircuite and Studio must adopt the verified immutable integration revision before
compiling and testing their callers. This evidence does not qualify waveform physics.

## Final Dependency Floor Compatibility

[Package.swift](Package.swift) owns the final exact CircuiteFoundation, CoreSpice
and DesignDatabase selectors. Their consumed canonical Core/Crypto/Foundation,
circuit-domain and database source contracts are unchanged. The existing actual
SQLite `candidateRoundTrip` test verifies this caller's publication, scalar
source-artifact-changing replacement, retained exact reopening and typed read
refusals. The single structural facet, local IR references, schema and bounded
reader contracts remain unchanged; existing schema/reader evidence remains valid.
This host-only adoption does not qualify solver physics or external source files.

## Public simulator dependency for graded sampling

The manifest selects the public simulator used by the SPICE profile adapter.
The schema still consumes CoreSpiceIR only. Require unchanged IR sources,
canonical parameter and vector round trips, typed scalar patch refusals and
the actual SQLite candidate publication and reopening tests on clean HTTPS
checkouts. Solver execution and host-wide dependency resolution have separate
verification owners.
