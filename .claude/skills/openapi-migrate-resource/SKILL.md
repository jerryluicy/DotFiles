---
name: openapi-migrate-resource
description: Migrate an existing JAX-RS resource to implement its generated OpenAPI interface. Two-phase workflow — (1) align spec + write safety net test against current code, (2) refactor resource to implement generated interface and verify the same test still passes. Use when a service already has OpenAPI code generation wired up and you need to migrate individual resources one at a time.
---

# OpenAPI: Migrate Existing Resource to Generated Interface

Two-phase workflow for migrating an existing JAX-RS resource class to implement a generated `*Api` interface without breaking the public API contract. Only the REST adapter layer changes — service, DAO, and client code remain untouched.

**Prerequisite:** OpenAPI code generation must already be wired up for the service module (see `/openapi-codegen-setup`).

**Input:** `$ARGUMENTS` — the resource class to migrate (e.g. `DeploymentTierPerformanceResource` or `monitoring/DeploymentTierPerformanceResource`). If not provided, ask the user which resource to migrate.

---

## Architecture recap

```
OpenAPI spec (YAML)
  → openapi-generator-maven-plugin
    → Generated *Api interface (JAX-RS annotations, @PreAuthorize, bean validation)
    → Generated DTOs (request/response, enums with @JsonValue)

Existing Resource (manual JAX-RS annotations, manual validation, core DTOs)
  → calls Service layer (unchanged)
    → calls DAO layer (unchanged)

Migrated Resource (implements *Api, maps generated ↔ core DTOs)
  → same Service call
    → same DAO call
```

**Key principle:** The generated interface defines the HTTP contract (path, method, content types, authorization, bean validation). The resource class becomes a thin adapter that maps between generated DTOs and core DTOs.

---

## The safety net is sacred

Once the Phase 1 safety-net test is green and the user has confirmed the GATE, **DO NOT modify the test in any way during Phase 2**. The test exists to detect contract changes introduced by the migration. Modifying an assertion to match post-migration behavior turns a real regression into a silent contract change — the exact failure mode the safety net was created to prevent.

If a test fails after the migration: **the migration broke a contract**. Fix the resource (or the spec — see Phase 1, step 2 — alignment) until the test passes **with no test modifications**. A genuinely intentional contract change is a separate, deliberate decision made BEFORE writing the safety net — never retroactively by editing assertions in Phase 2.

This rule supersedes any "expected failure" framing. Earlier versions of this skill suggested updating null-field assertions when serialization shifted from NON_NULL to JSON null; that guidance was wrong. The fix is in the spec/resource (see "Choose the return type up front" below and the Step 7 troubleshooting), not the test.

---

## Phase 1 must leave main compiling

**In Phase 1, never add an operation (path + HTTP method) to the spec.** Adding one adds an abstract method to the generated `*Api` interface. The resource is still hand-written and does not implement that method yet, so main compilation fails (`... is not abstract and does not override abstract method ...`). The safety net then cannot run against the current code, which defeats its purpose.

- Phase 1 spec edits are allowed only to **align an operation that already exists in the spec**, or to add/alter schemas that no existing operation uses yet.
- If the operation is **new to the spec**, draft its YAML in the conversation (or plan) in Phase 1 — including the `x-return-response` decision — but do not write it to the spec file until Phase 2, Step 5.
- Because the generated test client has no method for a new operation until the spec declares it, the Phase 1 safety net for a new operation uses a temporary raw-HTTP transport (see Step 3) and is ported to the generated client in Step 8.

---

## Checklist

- [ ] Phase 1 — Spec alignment + safety net test
  - [ ] Step 1 — Catalog current resource behavior
  - [ ] Step 2 — Align spec with current code (existing operations only — new operations are drafted, not applied)
  - [ ] Step 3 — Write safety net integration test
  - [ ] Step 4 — Run test against current resource — all green
  - [ ] **GATE** — User confirms Phase 1 is green
- [ ] Phase 2 — Migration
  - [ ] Step 5 — Regenerate sources (new operation: apply the drafted spec first)
  - [ ] Step 6 — Refactor resource to implement generated interface
  - [ ] Step 7 — Run same test — all green
  - [ ] Step 8 — Port the safety net to the generated test client (new operations only)

---

# Phase 1: Spec alignment + safety net test

## Step 1 — Catalog current resource behavior

Read the current resource class and document:

| Aspect | What to look for |
|---|---|
| Class-level `@Path` | The base path segment |
| Method-level `@Path` | Sub-path for each endpoint |
| HTTP method | `@GET`, `@POST`, etc. |
| `@PreAuthorize` | Kind and actions |
| `@Consumes` / `@Produces` | Media types |
| Return type | `Response` vs typed return |
| Request body type | Core DTO class, its fields, defaults, and validation annotations |
| Manual validations | Null checks, range checks, empty-collection checks — note the exact conditions and HTTP status codes |
| Serialization | Does it use `JsonUtils.toJsonString(...)` (NON_NULL) or return an object (Jersey serialization)? |
| Service method signature | What the service layer expects and returns |

Also read the core request/response DTOs to understand field types, defaults, and any Jackson annotations (`@JsonFormat`, `@JsonPropertyOrder`, enum `toString()` behavior).

---

## Step 2 — Align spec with current code

**File:** `<module>/service/src/spec/<spec-file>.yaml`

The spec must match current behavior exactly before migration.

> **New operation?** If the operation is not in the spec yet, do **not** add it now — see "Phase 1 must leave main compiling". Draft the YAML below in the conversation, make the `x-return-response` decision, and apply it in Step 5. Everything in this step still applies to the draft.

### Response types

If the current code returns a bare list (e.g. `List<MetricSeries>`) but the spec declares a wrapper object, fix the spec:

```yaml
# From wrapper:
schema:
  $ref: '#/components/schemas/WrapperResponse'
# To bare array:
schema:
  type: array
  items:
    $ref: '#/components/schemas/ItemType'
```

### Request constraints

Mirror manual validations as schema constraints:

| Manual validation | Spec constraint |
|---|---|
| `if (buckets > 50)` | `maximum: 50` on the property |
| `if (list.isEmpty())` | `minItems: 1` on the array property |
| `if (field == null)` | Add to `required` list, or mark `nullable: false` |
| `if (from > to)` | Cannot be expressed in OpenAPI — keep as manual validation in resource |

### Vendor extensions

Add `x-preauthorize` to match the current `@PreAuthorize` annotation:

```yaml
x-preauthorize:
  kind: AUTO_OPS      # match @AuthorizeItem(kind = ...)
  actions:
    - GET              # match actions = {Action.GET}
```

### Choose the return type up front (`x-return-response`)

This decision **must be made now**, before writing the safety net — once tests assert a serialization shape, changing the return type post-migration would force a test edit and violate the "safety net is sacred" rule.

| Current resource serialization | Spec setting | Generated interface return type | Migrated method body |
|---|---|---|---|
| `Response.ok(JsonUtils.toJsonString(...))` (NON_NULL — null fields omitted) | `x-return-response: true` | `Response` | Keep returning `Response.ok(JsonUtils.toJsonString(...))` — preserves NON_NULL contract end-to-end |
| Returns a typed object directly, fully non-nullable response shape | omit `x-return-response` | typed (e.g. `MetricsResponse`) | Return the typed object; Jersey's default mapper serializes |

**If you don't add `x-return-response: true` for a resource that uses `JsonUtils`, the migration WILL silently regress null-field serialization** (omitted → JSON null). The safety-net null assertion will fail in Phase 2 — and the only correct response then is to come back here, add `x-return-response: true`, regenerate, and adjust the resource. Do NOT modify the test.

```yaml
operationId: getDatasetMetrics
tags: [...]
security:
  - cookieAuth: []
x-preauthorize:
  kind: AUTO_OPS_PROJECT
  actions: [GET_SEARCH_AI_LAKE_DETAILS]
x-return-response: true   # current code uses JsonUtils → preserve NON_NULL via Response
```

### Enums

Ensure enum values in the spec match the **uppercase** constant names (`HOT`, `WARM`), not the lowercase `toString()` output.

---

## Step 3 — Write safety net integration test

**File:** `<module>/service/src/test/java/.../resources/<Resource>ITest.java`

Use the `AutoopsEmbeddedHttpServerUtil` pattern (see `InsightsResourceITest` in analyzer or `DeploymentTierPerformanceResourceITest` in monitoring for examples).

### FE-compatibility coverage (when frontend repo is available)

When the consuming frontend is available (e.g. `cloud-ui`), derive the safety net's **minimum required assertions** directly from the FE source — not from what the spec says or what you think the FE uses:

1. **Find the API call site.** Search `cloud-ui` for the endpoint path, the function that calls it, and the TypeScript type of the response. This is the ground truth for what the FE expects.
2. **Extract the exact request fields.** Document which fields are sent, in what format, and with what constant/default values. Build the test's request body from these (not from the full schema).
3. **Trace response consumption.** Find every place the response is read (transform functions, components, hooks) and note the specific fields accessed. These fields are your mandatory assertions; if any one of them is missing from the response after migration, the FE breaks silently.
4. **Assert FE-critical fields explicitly.** Even if the fields seem obvious, name them individually in the assertions — a generic `assertNotNull(body)` would not catch a field being renamed or dropped.
5. **Note but do not test FE-side dead code.** If the FE's TypeScript type declares a field that is never actually read, still assert it in the test for full contract fidelity — but call it out in a comment so it's clear it's not FE-critical.

Example annotation in test:
```java
// FE reads: response.maxHighSeverity — used for intensity normalization
assertEquals(3, body.get("maxHighSeverity").asInt());
// FE type declares maxCriticalSeverity but does not read it — asserted for full fidelity
assertEquals(2, body.get("maxCriticalSeverity").asInt());
```

This ensures that if the migration accidentally drops, renames, or changes the type of a field the FE depends on, the safety net catches it in Phase 2.

### Test structure

Choose the principal type based on the endpoint's authentication method:

| Spec `security` | Principal class |
|---|---|
| `cookieAuth` (UI endpoints) | `CloudUserAuthorizationPrincipal` |
| `apiKeyAuth` (API endpoints) | `ApiKeyUserAuthorizationPrincipal` |

```java
@ExtendWith(MockitoExtension.class)
class MyResourceITest {

    @Mock MyService myService;

    AutoopsEmbeddedHttpServer server;

    @BeforeEach
    void setUp() {
        server = AutoopsEmbeddedHttpServerUtil.builder()
                .withRootClassToScanPackages(MyResource.class)
                // UI endpoint (cookieAuth):
                .withPrincipal(new CloudUserAuthorizationPrincipal(
                        "test@elastic.co", "user-1", ACCOUNT_ID, "org-1", "deployment", null, null))
                // API endpoint (apiKeyAuth):
                // .withPrincipal(new ApiKeyUserAuthorizationPrincipal(ACCOUNT_ID, "test-api-key"))
                .withBinding(AutoopsEmbeddedHttpServerUtil.Binding.of(myService, MyService.class))
                .withDefaultHostAndPort()
                .build();
    }

    @AfterEach
    void tearDown() { server.stop(); }
}
```

### Calling the endpoint — use the generated test client

**Never hand-roll an HTTP client** (no `java.net.http.HttpClient` helper, no `callEndpoint(...)` method) in a safety-net test — the one exception is a new operation in Phase 1, see "New operation → temporary raw-HTTP transport" below. Each service module generates a typed test client from the same spec, through the `generate-*-test-client` executions in `<module>/service/pom.xml` and the templates in `build-conventions/openapi-test-client-templates/`:

| Spec | Generated client package (analyzer example) |
|---|---|
| `autoops-ui-api.yaml` | `co.elastic.autoops.analyzer.testclient.<Tag>Api` |
| `autoops-api.yaml` | `co.elastic.autoops.testclient.<Tag>Api` |
| `autoops-internal-api.yaml` | `co.elastic.autoops.testclient.internal.<Tag>Api` |

The output lands in `target/generated-test-sources/openapi-test-client`. If the module has no test-client execution yet, add one with `/openapi-codegen-setup` rather than writing a client by hand.

How the client behaves:
- **One method per `operationId`.** Each takes the path params and `Object body`, and has a second overload that also takes `extraHeaders` and `extraQueryParams`.
- **Success returns `HttpResponse<SuccessType>`.** The body is already deserialized into the generated model.
- **Any non-2xx throws `co.elastic.autoops.testclient.support.ClientException`.** `error.response()` is the raw `HttpResponse<String>`, with status, body and headers.
- **Bodies:** a generated model is serialized with `JsonUtils`. A `CharSequence` goes on the wire verbatim, which is the escape hatch for payloads the model can't express.

Constructing the client: spec paths are relative to the resource class `@Path`, so pass that prefix in the base URI:

```java
analysisApi = new co.elastic.autoops.analyzer.testclient.AnalysisApi(server.getHost() + "/analyzer"); // class is @Path("analyzer")
// class @Path("/") → new XxxApi(server.getHost())
```

Success and error assertions:

```java
// 2xx — typed body
var response = analysisApi.getDeploymentClosedEvents(DEPLOYMENT_ID, request(5, 0));
assertEquals(200, response.statusCode());
assertEquals(42, response.body().getAnalyses().get(0).getId());

// non-2xx — ClientException carries the raw response
ClientException error = assertThrows(ClientException.class,
        () -> analysisApi.getDeploymentClosedEvents(DEPLOYMENT_ID, request(-1, 0)));
assertEquals(400, error.response().statusCode());
JsonNode body = JsonUtils.mapper.readTree(error.response().body());
assertEquals("BAD_REQUEST", body.path("error").path("type").asText());
```

Reference: `analyzer/service/src/test/java/com/opster/analyzer/resources/AnalysisResourceClosedEventsTest.java` and `InsightsResourceITest.java`.

#### New operation → temporary raw-HTTP transport

Applies only when the operation is new to the spec (the spec is untouched in Phase 1, so the generated client has no method for it). Write the safety net against the current resource with a minimal transport:

- Use `java.net.http.HttpClient` against `server.getHost() + "/<class-path>/<operation path>"`.
- Keep the transport in one or two private helpers (e.g. `post(String body) → HttpResponse<String>`), nothing else.
- Assert on the body with `JsonUtils.mapper.readTree(...)`, naming every field individually.
- Build bodies as raw JSON strings or `Map`s with uppercase enum strings; never serialize core DTOs.
- Mark the helper `// TEMPORARY: replaced by the generated test client in Step 8`.

### Required test cases

1. **Happy path** — the most important test:
   - Mock service to return rich data (multiple items, null-able fields set to null, multiple nested entries)
   - Assert HTTP 200
   - Use `ArgumentCaptor` to verify the service received the correct arguments (time range, enums, pagination values)
   - Assert every field, every nested array and every data point through the typed body's getters
   - Assert null-field serialization behavior (omitted vs JSON null — depends on current serialization method). The typed body can't tell an omitted field from a JSON `null`, because both deserialize to `null`. If the contract depends on that distinction, extend the test-client template to expose the raw body; don't hand-roll a client.

2. **Boundary tests** — for each numeric constraint:
   - Value AT the boundary → should pass (HTTP 200)
   - Value AT boundary + 1 → should fail (HTTP 400) + `verifyNoInteractions(service)`

3. **Validation error tests** — for each manual validation:
   - Invalid input → HTTP 400 + `verifyNoInteractions(service)`
   - Catches if migration accidentally reorders or removes validation

### Critical: request body construction

**Default to the generated request model.** Generated enums carry `@JsonValue` with the uppercase constant, so they round-trip correctly:

```java
private co.elastic.autoops.analyzer.api.ClusterEventsRequest request(int size, int offset) {
    return new co.elastic.autoops.analyzer.api.ClusterEventsRequest()
            .type(AnalysisType.STATUS_YELLOW).from(FROM).to(TO).size(size).offset(offset);
}
```

**Use a raw JSON string (`CharSequence`) only when the model can't produce the body:**
- the exact frontend payload, including fields that are no longer in the contract (e.g. `nodeIds: null`);
- **omitted** fields that have spec defaults — the typed model always serializes its defaults, so a "defaults apply" test needs a raw body;
- unknown or invalid enum values, missing required fields, and unknown extra properties.

```java
analysisApi.getDeploymentClosedEvents(DEPLOYMENT_ID,
        JsonUtils.toJsonString(Map.of("type", "NOT_A_TYPE", "from", FROM, "to", TO)));
```

**Never serialize core DTOs** (`JsonUtils.toJsonString(coreBuilder.build())`). The embedded server uses Jersey's default ObjectMapper, which does NOT have `READ_ENUMS_USING_TO_STRING`. Core enums often override `toString()` to return lowercase, so they serialize as lowercase and the server can't read them back. In raw maps, always use uppercase enum strings.

---

## Step 4 — Run test against current resource

```bash
mvn test -pl <module>/service -Dtest=<Resource>ITest
```

All tests must be green. If any fail, fix the test — not the resource. The test must pass against the CURRENT implementation before proceeding.

The baseline always runs, because Phase 1 never changes the generated `*Api` interface (see "Phase 1 must leave main compiling"). If `mvn` fails at main compilation with "does not override abstract method", you added a new operation to the spec — revert that edit and draft it instead.

**Agreed contract changes.** If the user deliberately chose a behaviour change before the test was written (e.g. a 500 error envelope instead of a swallowed `200 []`), the cases that pin it are expected to be red against the current code. List them explicitly at the GATE as "expected red — intentional contract change"; every other case must be green.

---

## GATE — Stop and wait for user confirmation

Do NOT proceed to Phase 2 until the user confirms they've seen the tests pass. Say:

> Phase 1 complete — spec aligned and safety net test green. Run `mvn test -pl <module>/service -Dtest=<Resource>ITest` to verify. When you're ready for Phase 2 (migration), let me know.

---

# Phase 2: Migration

## Step 5 — Regenerate sources

```bash
mvn generate-sources -pl <module>/service
```

**New operation:** first write the YAML drafted in Phase 1 into the spec file. Expect main compilation to fail until Step 6 is done — that is normal here, and the reason the spec edit waits for Phase 2.

Inspect the regenerated `*Api` interface to verify it reflects the spec (correct return type, `@PreAuthorize`, bean validation annotations like `@Max`).

---

## Step 6 — Refactor resource to implement generated interface

**File:** `<module>/service/src/main/java/.../resources/<Resource>.java`

### 6a — Class declaration

#### Single-endpoint resource (no siblings)

```java
@Slf4j
@Path("/")
public class MyResource implements MyGeneratedApi {
```

- Change `@Path` to `"/"` — the full path is on the interface method.
- Remove all other class-level JAX-RS annotations.

#### Shared-base-path resource (has other endpoints that share the base path)

When the resource hosts multiple endpoints under a shared base `@Path` (e.g. `@Path("analyzer")`), you **must not** change the class `@Path` and you **must not** extract the migrated endpoint into a new class:

- **Do NOT extract a second resource class.** Two JAX-RS resource classes registered for the same base path cause Jersey discovery shadowing — one class's endpoints are hidden by the other. The symptom is a 404 for the shadowed endpoints.
- **Keep the class-level `@Path`** exactly as-is. It will compose with the interface method's `@Path` to form the full URL.
- **Author the spec path relative to the class path.** If the class is `@Path("analyzer")` and the endpoint URL is `/analyzer/deployments/{id}/v2/events`, the spec path must be `/deployments/{id}/v2/events` — omitting the `analyzer` prefix that the class contributes.

```java
// Class keeps its existing @Path — do NOT change it
@Path("analyzer")
@Produces(MediaType.APPLICATION_JSON)
@Consumes(MediaType.APPLICATION_JSON)
public class AnalysisResource implements AnalysisApi {
    // ... other methods unchanged ...
```

The Phase-2 safety-net test verifies path composition automatically: if the spec path is wrong, the test gets a 404 and fails, which is the correct signal to fix the spec (never the test).

### 6b — Method signature

```java
@Override
public List<co.elastic.autoops.mymodule.api.ResponseDto> myMethod(
        String pathParam,
        co.elastic.autoops.mymodule.api.RequestDto request) {
```

- Add `@Override`.
- Remove all method-level JAX-RS annotations (`@POST`, `@Path`, `@Consumes`, `@Produces`, `@PreAuthorize`) — they are inherited from the interface.
- Remove `@Valid` from the parameter — it's on the interface.
- Change return type from `Response` to the typed return.
- Use FQN for generated types where they conflict with core types.

### 6c — Remove bean-validation-covered checks

Delete manual validations that the generated DTO now handles via annotations:

| Generated annotation | Replaces manual check |
|---|---|
| `@Max(50)` on getter | `if (request.getBuckets() > 50)` |
| `@NotNull` on getter | `if (request.getField() == null)` |
| `@Size(min=1)` on getter | `if (request.getList().isEmpty())` |

### 6d — Keep cross-field validations

Bean validation cannot express cross-field constraints. Keep manual checks and throw `BadRequestException`:

```java
if (timeRange.getFrom() > timeRange.getTo()) {
    throw new BadRequestException("Invalid time range");
}
```

Add null safety for boxed types in generated DTOs (`Long` vs `long`):

```java
if (timeRange.getFrom() == null || timeRange.getTo() == null || timeRange.getFrom() > timeRange.getTo()) {
```

### 6e — Add DTO mapping methods

```java
// Generated request → Core request
private com.opster.mymodule.client.beans.CoreRequest toCoreRequest(
        co.elastic.autoops.mymodule.api.GeneratedRequest request) {
    return CoreRequest.builder()
            .timeRange(new TimeRange(request.getTimeRange().getFrom(), request.getTimeRange().getTo()))
            .tiers(request.getTiers().stream().map(t -> CoreEnum.valueOf(t.name())).toList())
            .buckets(request.getBuckets())
            .build();
}

// Core response → Generated response
private List<co.elastic.autoops.mymodule.api.GeneratedResponse> toApiResponse(
        List<com.opster.mymodule.client.beans.CoreResponse> result) {
    return result.stream().map(item -> {
        var api = new co.elastic.autoops.mymodule.api.GeneratedResponse();
        api.setFieldA(item.getFieldA());
        api.setEnumField(item.getEnumField() != null
                ? co.elastic.autoops.mymodule.api.GenEnum.valueOf(item.getEnumField().name())
                : null);
        // Map nested structures...
        return api;
    }).toList();
}
```

**Enum mapping:** Always use `CoreEnum.valueOf(generatedEnum.name())` — both enums use the same constant names (uppercase). Do NOT use `toString()` (core enums often override it to return lowercase).

**Data point mapping:** If core uses `@JsonFormat(shape=ARRAY)` objects (e.g. `Metric` → `[timestamp, value]`), map to `List<BigDecimal>` for the generated type.

### 6f — Wire it together

```java
@Override
public List<GeneratedResponse> myMethod(String deploymentId, GeneratedRequest request) {
    int accountId = AuthorizationUtils.getAccountId(securityContext);
    // manual cross-field validations...
    var coreRequest = toCoreRequest(request);
    var result = myService.doWork(accountId, deploymentId, coreRequest);
    return toApiResponse(result);
}
```

---

## Step 7 — Run same test

```bash
mvn test -pl <module>/service -Dtest=<Resource>ITest
```

### Expected: all green

If so, migration is complete.

## Step 8 — Port the safety net to the generated test client (new operations only)

Only when Phase 1 used the temporary raw-HTTP transport. After Step 7 is green, replace the transport helper and its call sites with the generated `<Tag>Api` client (see "Calling the endpoint").

- Every change must be a pure transport translation: JsonNode path → typed getter, raw error body → `ClientException.response()`. Stubs, verifications, request values and expected values stay identical.
- Assertions the typed body can't express (omitted field vs JSON `null`) stay on the raw body.
- Re-run until green. This is the one sanctioned test edit: it changes the transport, never the contract.

### If a test fails — fix the implementation, NEVER the test

The safety net is sacred (see top of this skill). A red test in Phase 2 means the migration changed observable behavior. Fix the resource, the spec, or both — but **do not modify the test assertion**.

#### Common cause: null-field assertion fails (NON_NULL → JSON null)

Symptom: `assertFalse(node.has("optional_field"))` fails because the field is now present with value JSON `null`.

Cause: the migrated method returns a typed value, so Jersey's default ObjectMapper handles serialization (which writes nulls). The original code used `JsonUtils.toJsonString(...)` (NON_NULL).

Fix (NOT a test change): go back to Phase 1, step 2 and add `x-return-response: true` to the operation. Regenerate. The interface method now returns `Response`; the resource keeps `Response.ok(JsonUtils.toJsonString(...))`. Re-run — green with the test untouched.

#### Other failure types

If a happy-path captor assertion fails: a generated DTO field maps wrong, or the captor expectation reflects a behavior the original code didn't actually have. Check the resource mapping; if the test was wrong about pre-migration behavior, the alignment in Phase 1 step 2 was incomplete — go back and fix it there before Phase 2.

If a validation test fails: bean-validation annotations on the generated DTO don't match the original record's. Adjust the spec (`required`, `minimum`, `minItems`, etc.) so the regenerated DTO matches the original validation surface, then re-run.

---

## Common pitfalls

| Pitfall | Fix |
|---|---|
| Test sends lowercase enum values but server rejects | Embedded server uses default ObjectMapper (no `READ_ENUMS_USING_TO_STRING`). Use uppercase strings in test request JSON. |
| Null-field assertion fails after migration | The migration regressed serialization (NON_NULL → JSON null). **Do NOT touch the test.** Add `x-return-response: true` to the operation in the spec, regenerate, and keep the resource returning `Response.ok(JsonUtils.toJsonString(...))`. The safety net then passes unchanged. |
| 404 after migration | `@Path` duplication — resource class must use `@Path("/")`, full path comes from interface method. |
| Enum mapping fails at runtime | Don't use `importMappings` for core enums — `toString()` returns lowercase but generated enums use uppercase `@JsonValue`. Map via `valueOf(name())`. |
| Lombok `@Builder` produces null/zero fields | `@Builder` without `@Builder.Default` ignores field initializers. Set all fields explicitly in `toCoreRequest()`. |
| Bean validation doesn't fire | Verify `@Valid` is on the interface method parameter. JAX-RS inherits annotations from interface only if the override adds NO JAX-RS annotations. |
| `ConstraintViolationException` not mapped to 400 | Verify `ConstraintViolationExceptionMapper` is registered (standard in `service-core`). |
| Generated request has defaults that mask empty input | Generated DTOs may have default lists (e.g. all tiers). Sending `"tiers": []` overrides the default — keep the empty-collection validation. |
| Test uses wrong principal type | UI endpoints (`security: cookieAuth`) must use `CloudUserAuthorizationPrincipal`. API endpoints (`security: apiKeyAuth`) use `ApiKeyUserAuthorizationPrincipal`. Check the spec's `security` block. |
| 404 after migration (shared-base-path) | Two resource classes registering the same base `@Path` cause Jersey discovery shadowing. **Never** extract a migrated endpoint into a separate class if the original class has sibling endpoints. Keep the class-level `@Path` and author the spec path relative to it. |
| Main stops compiling in Phase 1 after a spec edit | You added a new operation to the spec in Phase 1. Revert it, draft the YAML instead, and apply it in Step 5. See "Phase 1 must leave main compiling". |
| Safety net uses a hand-rolled HTTP helper | Allowed only as the temporary Phase 1 transport for an operation that is new to the spec. Otherwise use the generated test client (`<module>` `testclient` package); for a new operation, port to it in Step 8. See "Calling the endpoint" in Step 3. |
| Test client gets 404 on a shared-base-path resource | Spec paths are relative to the class `@Path`. Construct the client with `server.getHost() + "/<class-path>"`, e.g. `"/analyzer"`. |
| Error test fails with an uncaught `ClientException` | Non-2xx always throws. Wrap the call in `assertThrows(ClientException.class, ...)` and assert on `error.response()`. |
| "Defaults apply when omitted" test passes vacuously | The typed request model always serializes its defaults. Send a raw JSON string that omits the field. |
| Phase 2 needs a new injected mapper → safety-net setup must change | The embedded server uses HK2 with explicit `Binding`s, so a new `@Inject` collaborator on the resource forces new bindings in every test that boots it. Prefer a stateless static mapper (`@UtilityClass`, like `AnalysisTypeMapper`) so the safety net stays untouched. |
| Safety net misses a FE regression | Test body assertions are too coarse (`assertNotNull(body)` etc.). The safety net must assert every field the frontend actually reads — search the consuming frontend repo for the response type and trace every property access. See "FE-compatibility coverage" in Step 3. |

---

## References

| What | Where |
|---|---|
| OpenAPI codegen setup skill | `.claude/commands/openapi-codegen-setup.md` |
| Mustache templates | `build-conventions/openapi-templates/` |
| Test harness | `test-utils/services/` — `AutoopsEmbeddedHttpServerUtil` |
| Generated test client templates | `build-conventions/openapi-test-client-templates/` (`api.mustache`, `clientException.mustache`, `typedHttpResponse.mustache`) |
| Test client wiring | `generate-*-test-client` executions in `<module>/service/pom.xml` (e.g. `analyzer/service/pom.xml`) |
| Safety net using the test client | `analyzer/service/src/test/java/com/opster/analyzer/resources/AnalysisResourceClosedEventsTest.java`, `InsightsResourceITest.java` |
| PoC: migrated resource | `monitoring/service/src/main/java/.../resources/DeploymentTierPerformanceResource.java` |
| PoC: safety net test | `monitoring/service/src/test/java/.../resources/DeploymentTierPerformanceResourceITest.java` |
| Jackson config (`NON_NULL`, enum settings) | `infrastructure/json/src/main/java/com/opster/json/JsonUtils.java` |
| Security filter (interface annotation scanning) | `service-core/src/main/java/.../ws/filters/InitSecurityFilter.java` |
