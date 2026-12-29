# CircuitDesignDatabaseIntegration acceptance

## Tool and agent responsibility

The workspace [responsibility separation](../../AGENTS.md) governs this package.

The caller authors every circuit candidate. Admission returns the violated
invariant as a stable code and the offending value. It never proposes a circuit
change or a retry, and carries no suggested action.

| Acceptance | Verification |
|---|---|
| An inadmissible circuit yields its code and no suggested action | CircuitDatabaseRuntimeTests |
