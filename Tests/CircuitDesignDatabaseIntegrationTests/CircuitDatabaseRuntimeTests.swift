import CircuiteFoundation
import CircuiteFoundationCrypto
import CircuitDesignDatabaseRuntimeAdapter
import CircuitDesignDatabaseSchema
import Database
import DesignDatabaseCore
import DesignDatabaseRuntime
import Foundation
import CoreSpiceIR
import Testing

@Suite("Circuit DesignDatabase runtime")
struct CircuitDatabaseRuntimeTests {
    @Test("candidate circuit commits and reads from its exact revision")
    func candidateRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("circuit-runtime-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) } }
        let containers = CircuitSQLiteTestContainerProvider(path: directory.appendingPathComponent("database.sqlite").path)
        let authorizer = CircuitReadTestAuthorizer()
        let registration = try DesignDatabaseRuntimeRegistrationBuilder().build(
            schemaVersion: Schema.Version(1, 0, 0),
            contributions: [
                try CircuitDesignDatabaseRuntimeAdapter().contribution(),
            ]
        )
        let locator = try DesignDatabaseLocator(
            namespace: "tests",
            segments: ["circuit-integration"]
        )
        let databaseID = try DesignDatabaseID(high: 21, low: 22)
        let genesisRevisionID = DesignRevisionID(high: 0, low: 1)
        let subjectScopeID = try DesignAuthorizationSubjectScopeID(
            high: 23,
            low: 24
        )
        let createOperationID = try DesignDatabaseOperationID(
            rawValue: "create-circuit"
        )
        let capabilities = try DesignCapabilitySet([])
        let canonicalCreate = try DesignDatabaseRuntimeGenesisRequest(
            locator: locator,
            databaseID: databaseID,
            genesisRevisionID: genesisRevisionID,
            authorizationSubjectScopeID: subjectScopeID,
            operationID: createOperationID,
            declaredFeatureCapabilities: capabilities,
            initialSchemaBundle: registration.designSchemaBundle,
            registrationDigest: registration.registrationDigest
        )
        let provider = DesignDatabaseRuntimeProvider(
            registration: registration,
            containerProvider: containers,
            authorizationSubjectScopeID: subjectScopeID,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([
                .read,
                .proposeCandidate,
                .inspectOwnOperationOutcome,
                .retain,
            ]),
            authorizer: authorizer
        )
        let handle = try await provider.create(
            DesignDatabaseCreateRequest(
                locator: locator,
                databaseID: databaseID,
                genesisRevisionID: genesisRevisionID,
                operationID: createOperationID,
                initialSchemaBundle: registration.designSchemaBundle,
                declaredFeatureCapabilities: capabilities,
                requestDigest: canonicalCreate.requestDigest
            )
        )
        defer {
            _ = await handle.close()
            _ = await provider.close()
        }
        let genesis = handle.genesisRevision
        let closedGenesis = try await handle.openSnapshot(at: genesis)
        #expect(await closedGenesis.close() == .closed)
        await #expect(throws: DesignDatabaseRuntimeReadError.snapshotClosed) {
            try await CircuitDesignDatabaseSnapshotReader().readCircuit(from: closedGenesis, budget: CircuitDatabaseReadBudget())
        }
        let snapshot = try await handle.openSnapshot(at: genesis)
        defer { _ = await snapshot.close() }
        let state = try makeCircuitState()
        let plan: DesignMutationPlan
        do {
            plan = try CircuitDatabaseMutationPlanCompiler().compile(
                state,
                segmentID: DesignMutationPlanSegmentID(
                    rawValue: "structural-circuit"
                ),
                databaseID: databaseID,
                baseRevision: genesis,
                designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
                dependencyRootDigest: snapshot.dependencyRootDigest,
                semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
                sourceEvidenceDigest: try digest("circuit-source-evidence")
            )
            _ = await snapshot.close()
        } catch {
            _ = await snapshot.close()
            throw error
        }
        try await expectRejectionWithoutProposal(of: plan, through: handle)
        let operationID = try DesignDatabaseOperationID(
            rawValue: "import-structural-circuit"
        )
        let submission = DesignCommitSubmission(
            operationID: operationID,
            plan: plan,
            requestDigest: try DesignMutationPlanDigest.request(
                operationID: operationID,
                planDigest: plan.planDigest,
                using: SHA256ContentDigester()
            )
        )
        let receipt: DesignCommitReceipt
        switch try await handle.submit(submission) {
        case .committed(let committed):
            receipt = committed
        case .rejected(let rejection):
            throw CircuitDatabaseRuntimeTestFailure(
                "Candidate rejected: \(rejection)"
            )
        case .outcomeUnknown:
            throw CircuitDatabaseRuntimeTestFailure(
                "The candidate outcome was unknown."
            )
        }
        let candidate = try await handle.openSnapshot(
            at: receipt.candidateRevision
        )
        defer { _ = await candidate.close() }
        let reader = CircuitDesignDatabaseSnapshotReader()
        let stored = try await reader.readCircuit(
            from: candidate,
            budget: CircuitDatabaseReadBudget()
        )

        #expect(stored == state)
        #expect(
            try await handle.commitStatus(
                operation: receipt.operation,
                requestDigest: submission.requestDigest
            ) == .committed(receipt)
        )
        let restored = try #require(stored).domainCircuit()
        #expect(restored.nodes.map(\.id).sorted() == state.nodes.map(\.id))
        #expect(restored.branches.map(\.id).sorted() == state.branches.map(\.id))
        let behavioral = try #require(restored.instances.first { $0.name == "B1" })
        let voltage = try #require(restored.instances.first { $0.name == "V1" })
        #expect(behavioral.referencedBranches == voltage.ownedBranches && behavioral.referencedBranches.count == 1)
        let document = try CircuitDatabaseCanonicalDocument(state: state)
        let exactBudget = try CircuitDatabaseReadBudget(maximumDocumentByteCount: document.canonicalData.count)
        #expect(try await reader.readCircuit(from: candidate, budget: exactBudget) == state)
        do {
            _ = try await reader.readCircuit(from: candidate,
                budget: CircuitDatabaseReadBudget(maximumDocumentByteCount: document.canonicalData.count - 1))
            Issue.record("Circuit bytes exceeded the caller limit.")
        } catch CircuitDatabaseReadError.documentByteBudgetExceeded {}
        let originalPage = try #require(document.pages.first)
        #expect(document.pages.count == 1)
        var corruptPage = originalPage
        corruptPage.documentByteCount = UInt64.max
        try await containers.rewriteCircuitPage(corruptPage)
        do {
            _ = try await reader.readCircuit(from: candidate, budget: exactBudget)
            Issue.record("Unbounded circuit metadata reached buffer reservation.")
        } catch CircuitDatabaseReadError.documentByteBudgetExceeded {}
        corruptPage.documentByteCount = 1
        try await containers.rewriteCircuitPage(corruptPage)
        do {
            _ = try await reader.readCircuit(from: candidate, budget: CircuitDatabaseReadBudget(maximumDocumentByteCount: 1))
            Issue.record("Circuit payload exceeded cumulative byte admission.")
        } catch CircuitDatabaseReadError.documentByteBudgetExceeded {}
        corruptPage = originalPage
        corruptPage.documentByteCount -= 1
        try await containers.rewriteCircuitPage(corruptPage)
        do {
            _ = try await reader.readCircuit(from: candidate, budget: exactBudget)
            Issue.record("Circuit bytes did not match their complete payload.")
        } catch CircuitDatabaseReadError.byteCountMismatch {}
        corruptPage = originalPage
        corruptPage.payload = ByteString(repeating: 0, count: originalPage.payload.count)
        try await containers.rewriteCircuitPage(corruptPage)
        do {
            _ = try await reader.readCircuit(from: candidate, budget: exactBudget)
            Issue.record("Circuit corruption passed the exact facet root.")
        } catch CircuitDatabaseReadError.facetRootMismatch {}
        corruptPage = originalPage
        corruptPage.ordinal = 1
        try await containers.rewriteCircuitPage(corruptPage)
        do {
            _ = try await reader.readCircuit(from: candidate, budget: exactBudget)
            Issue.record("Noncontiguous circuit pages were accepted.")
        } catch CircuitDatabaseReadError.nonContiguousPages {}
        try await containers.rewriteCircuitPage(originalPage)
        #expect(await candidate.close() == .closed)
        let replacementArtifact = try ArtifactReference(digest: digest("replacement-source"), byteCount: 257,
            descriptor: state.sourceArtifact.descriptor)
        let changed = try CircuitDatabaseParameterPatchApplier().apply(
            [CircuitDatabaseNumericParameterPatch(instanceName: "R1", parameterName: "r", value: 1_250)],
            to: state, sourceArtifact: replacementArtifact)
        #expect(changed.nodes == state.nodes && changed.branches == state.branches)
        #expect(changed.sourceArtifact != state.sourceArtifact)
        let replacement = try await publish(changed, at: receipt.candidateRevision,
            operation: "replace-circuit-source", handle: handle)
        let changedDocument = try CircuitDatabaseCanonicalDocument(state: changed)
        #expect(changedDocument.facetRootDigest != document.facetRootDigest)
        let facet = try CircuitDatabaseFacet.structural.designFacetID
        #expect(replacement.facetRoots.first { $0.facetID == facet }?.digest == changedDocument.facetRootDigest)
        let changedSnapshot = try await handle.openSnapshot(at: replacement.candidateRevision)
        defer { _ = await changedSnapshot.close() }
        #expect(try await reader.readCircuit(from: changedSnapshot, budget: CircuitDatabaseReadBudget()) == changed)
        #expect(await changedSnapshot.close() == .closed)
        #expect(try await handle.resolve(.named(.main)) == genesis)
        let retentionOperation = try DesignDatabaseOperationID(rawValue: "retain-original-circuit")
        let claimID = try DesignRevisionRetentionID(rawValue: "original-circuit-input")
        let reason = try DesignRevisionRetentionReason(rawValue: "domain-input")
        let retention = DesignRevisionRetentionRequest(operationID: retentionOperation, claimID: claimID,
            revision: receipt.candidateRevision, reason: reason, evidenceDigest: document.facetRootDigest,
            requestDigest: try DesignRevisionRetentionDigest.retainingRequest(operationID: retentionOperation,
                claimID: claimID, revision: receipt.candidateRevision, reason: reason,
                evidenceDigest: document.facetRootDigest, using: SHA256ContentDigester()))
        guard case .applied = try await handle.retain(retention) else {
            throw CircuitDatabaseRuntimeTestFailure("Retention was not applied.")
        }
        #expect(await handle.close() == .closed)
        #expect(await provider.close() == .closed)
        let reopenedProvider = DesignDatabaseRuntimeProvider(registration: registration,
            containerProvider: containers, authorizationSubjectScopeID: subjectScopeID,
            creationRequestedAuthorization: DesignDatabaseAuthorizationGrantSet([.read]), authorizer: authorizer)
        let reopened = try await reopenedProvider.open(DesignDatabaseOpenRequest(locator: locator,
            expectedDatabaseID: databaseID, requiredFeatureCapabilities: capabilities,
            requestedAuthorization: DesignDatabaseAuthorizationGrantSet([.read])))
        defer {
            _ = await reopened.close()
            _ = await reopenedProvider.close()
        }
        let claim = try #require(await reopened.currentRetentionClaim(claimID: claimID))
        #expect(claim.revision == receipt.candidateRevision && claim.ownerSubjectScopeID == subjectScopeID)
        #expect(claim.generation == 1 && claim.state == .active)
        let retainedSnapshot = try await reopened.openSnapshot(at: claim.revision)
        defer { _ = await retainedSnapshot.close() }
        let retained = try #require(await reader.readCircuit(from: retainedSnapshot, budget: exactBudget))
        #expect(retained == state && retained.sourceArtifact != changed.sourceArtifact)
        let retainedIR = try retained.domainCircuit()
        #expect(retainedIR.nodes == restored.nodes && retainedIR.branches == restored.branches)
        let reprojected = try retainedIR.instances.map { try CircuitDatabaseInstance($0) }
        #expect(reprojected == state.instances)
        #expect(await retainedSnapshot.close() == .closed)
        await authorizer.setReadAllowed(false)
        do {
            _ = try await reopened.openSnapshot(at: claim.revision)
            Issue.record("Revoked circuit read admission opened a new snapshot.")
        } catch DesignDatabaseError.unauthorized {}
        #expect(await reopened.close() == .closed)
        #expect(await reopenedProvider.close() == .closed)
    }

    private func publish(_ state: CircuitDatabaseState, at revision: DesignRevisionReference,
        operation: String, handle: any DesignDatabaseHandle) async throws -> DesignCommitReceipt {
        let snapshot = try await handle.openSnapshot(at: revision)
        defer { #expect(await snapshot.close() == .closed) }
        let plan = try CircuitDatabaseMutationPlanCompiler().compile(state,
            segmentID: DesignMutationPlanSegmentID(rawValue: "structural-replacement"), databaseID: handle.databaseID,
            baseRevision: revision, designSchemaBundleDigest: snapshot.designSchemaBundleDigest,
            dependencyRootDigest: snapshot.dependencyRootDigest,
            semanticDependencyGraphDigest: snapshot.semanticDependencyGraphDigest,
            sourceEvidenceDigest: state.sourceArtifact.digest)
        let operationID = try DesignDatabaseOperationID(rawValue: operation)
        let submission = DesignCommitSubmission(operationID: operationID, plan: plan,
            requestDigest: try DesignMutationPlanDigest.request(operationID: operationID,
                planDigest: plan.planDigest, using: SHA256ContentDigester()))
        guard case .committed(let receipt) = try await handle.submit(submission) else {
            throw CircuitDatabaseRuntimeTestFailure("The structural replacement was not committed.")
        }
        return receipt
    }

    private func digest(_ value: String) throws -> ContentDigest {
        try CircuitDatabaseDigesting.sha256(Array(value.utf8))
    }

    /// Submits undecodable circuit state and checks that its diagnostic states only the failure.
    private func expectRejectionWithoutProposal(
        of plan: DesignMutationPlan,
        through handle: any DesignDatabaseHandle
    ) async throws {
        let digester = SHA256ContentDigester()
        let valid = try #require(plan.segments.first)
        let payload = Array("{}".utf8)
        let segment = try DesignMutationPlanSegment(
            id: valid.id,
            schemaID: valid.schemaID,
            schemaVersion: valid.schemaVersion,
            adapterVersion: valid.adapterVersion,
            targetFacet: valid.targetFacet,
            payload: payload,
            payloadDigest: try DesignMutationPlanDigest.payload(payload, using: digester),
            expectedWriteCount: valid.expectedWriteCount
        )
        let invalid = DesignMutationPlan(
            databaseID: plan.databaseID,
            baseRevision: plan.baseRevision,
            designSchemaBundleDigest: plan.designSchemaBundleDigest,
            dependencyRootDigest: plan.dependencyRootDigest,
            semanticDependencyGraphDigest: plan.semanticDependencyGraphDigest,
            sourceEvidenceDigest: plan.sourceEvidenceDigest,
            budget: plan.budget,
            segments: [segment],
            planDigest: try DesignMutationPlanDigest.plan(
                databaseID: plan.databaseID,
                baseRevision: plan.baseRevision,
                designSchemaBundleDigest: plan.designSchemaBundleDigest,
                dependencyRootDigest: plan.dependencyRootDigest,
                semanticDependencyGraphDigest: plan.semanticDependencyGraphDigest,
                sourceEvidenceDigest: plan.sourceEvidenceDigest,
                budget: plan.budget,
                segments: [segment],
                using: digester
            )
        )
        let operationID = try DesignDatabaseOperationID(rawValue: "reject-invalid-circuit")
        let result = try await handle.submit(DesignCommitSubmission(
            operationID: operationID,
            plan: invalid,
            requestDigest: try DesignMutationPlanDigest.request(
                operationID: operationID,
                planDigest: invalid.planDigest,
                using: digester
            )
        ))
        guard case .rejected(let rejection) = result,
              case .validationFailed(let diagnostics, _) = rejection.reason else {
            throw CircuitDatabaseRuntimeTestFailure("Expected a validation rejection, got \(result)")
        }
        #expect(diagnostics.map(\.code.rawValue) == ["CIRCUIT_PAYLOAD_INVALID"])
        #expect(diagnostics.allSatisfy { $0.suggestedActions.isEmpty })
    }
}

private struct CircuitDatabaseRuntimeTestFailure: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
