# CircuitDesignDatabaseIntegration

Host-only DesignDatabase integration for structural SPICE circuits, devices, nodes,
parameters, and exact dependency bindings.

## Responsibility

| This package owns | This package does not own |
|---|---|
| `CircuitDesignDatabaseSchema`: canonical circuit representation, validation, and paging | SPICE simulation or numerical analysis |
| `CircuitDesignDatabaseRuntimeAdapter`: exact-base plan compilation and bounded snapshots | DesignDatabase backend/provider selection |
| Stable circuit object identity and exact PDK/model source bindings | FlowRuntime, review, approval, or release policy |
| IR → candidate → exact snapshot → IR round-trip evidence | Simulation, LVS, or electrical verdict evidence |

Engine results remain exact-revision evidence and are not stored as circuit state.

## Verification

```bash
swift build --build-tests -j 4 \
  -Xswiftc -Xfrontend -Xswiftc -disable-round-trip-debug-types
```
