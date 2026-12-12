# ADM-06 deployed verification protocol (written, never executed)

**Status: a protocol, not evidence.** Nothing in this document has been run. It exists so that the
measurement, if it is ever authorised, produces evidence a reviewer can rely on. It requires a
separate explicit deployment authorisation that does not exist today, and it performs no fault
injection.

## 1. The requirement, unchanged

Baseline section 19.5, line 1734: *"Following a successfully committed tenant suspension, any new
tenant-scoped request initiated by a Guest or Customer must receive 404 no later than 60,000 ms
after the suspension response completes, regardless of when the relevant process's tenant-resolution
cache entry was populated. The requirement applies across application instances, assuming
authoritative database availability. A maximum 30-second tenant-resolution cache TTL and
post-commit local invalidation are the accepted implementation approach. Expired cache entries must
not be served as a fallback when resolution fails."*

Two things this protocol must never blur: the requirement is **60,000 ms**, and the **30,000 ms TTL**
is the implementation's bound underneath it, not a substitute for the measurement.

## 2. Preconditions (all mandatory before a single measurement counts)

- Two genuinely separate deployed application instances, each directly addressable on its own URL,
  so a request can be pinned to a chosen instance. A single instance behind a load balancer is not
  enough, and neither is two replicas that cannot be addressed individually.
- One shared database, with read access to confirm the tenant status actually committed.
- A Super Admin account able to complete step-up, and both a Guest session and a Customer session
  for the tenant under test.
- NTP-synchronised clocks on the client and the instances, with the maximum observed offset
  recorded. Any measurement whose uncertainty could hide a breach is reported as inconclusive, not
  as a pass.
- A way to see which instance answered, and the ability to confirm that the load balancer or edge
  did not serve the request or cache the response.

## 3. Proving instance identity

For every request in the measurement, record: the operation, the timestamp, the responding
**instance id**, the HTTP status, a correlation id, and the matching server-side log line or
database record. Instance identity must come from a trustworthy source — a response header the
application sets itself, or the instance's own log — not from an inference about routing.

The measurement is only valid if it also shows that the suspension was processed by instance **A**
and that the post-suspension request was processed by a genuinely separate instance **B**. If B
cannot be shown to be separate, or if any request could have been served by A, the run is void.
Record the load balancer configuration in effect (or the direct URLs used) so a reviewer can see
that no silent routing to the same instance was possible, and confirm that no edge cache or CDN
invalidation took part in producing the 404.

## 4. The acceptance clock

- **Start:** the moment the suspension response **on A completes**.
- **End:** the moment the first valid **404 from B completes**.
- **Authoritative measurement:** response-completion to 404-completion, in milliseconds.
- **Additional diagnostic, not a substitute:** the database commit timestamp to the 404 completion.
  It is conservative in the other direction and is reported beside the authoritative number, never
  in place of it.

Record every element: the database commit timestamp, the suspension response completion, every
poll's send and completion time, and the first 404 completion time.

## 5. Polling and uncertainty

Poll B at **no more than 500 ms** intervals. State the interval actually used and the delay actually
observed between the start of a poll and its completion. Report the network round-trip and the clock
offset as a single stated uncertainty. If the observed 404 arrives at *T* and the uncertainty is
±*U*, the honest statement is "*T* ± *U*", never the smaller number alone, and never rounded down.
If *T* + *U* could exceed 60,000 ms, the result is inconclusive rather than a pass.

## 6. Scenarios that must be covered

1. **Warm-cache suspension.** B has resolved the tenant recently, so its entry has almost the full
   30 s TTL ahead of it. This is the worst case and the one the requirement is written for.
2. **Cold-cache suspension.** B has no entry, or an expired one. The 404 should be immediate.
3. **Repeated suspension.** A suspend, reactivate, suspend sequence, to show the second suspension
   behaves like the first.
4. **Both identities.** The same measurement for a Guest request and for a Customer request.
5. **Across instances.** The measurement repeated with the roles of A and B swapped, so neither
   instance is privileged in the evidence.
6. **Post-suspension operations.** The tenant-scoped operations the requirement covers (browsing,
   product detail, favorites for a Customer), each recorded separately rather than one standing in
   for all.
7. **The 404 is the right 404.** For each measurement, confirm the 404 is the tenant-resolution
   outcome — the same error envelope as an unknown tenant, with no leaked detail — and not an
   unrelated failure such as a crashed instance, a routing miss or a rate limit. A 404 produced by
   the wrong layer proves nothing.

## 7. Reactivation (kept separate on purpose)

The requirement's 60,000 ms clock is about **suspension** producing a 404. Reactivation is the
negative-to-positive transition: a suspended tenant becomes visible again. The baseline does not
state a timing requirement for it, and this protocol does not invent one. What should be recorded
is qualitative and factual: after reactivation, how long until B answers a normal response, and
whether B ever served a cached negative entry past that point. If a timing bound for reactivation
is wanted, it is a baseline decision, not something to be inferred from this document. That is an
open question, recorded as such.

## 8. Failure handling — a separate optional test, not part of this session

Verifying that a resolver or database failure produces an error rather than a stale 200 (the
requirement's last sentence) needs deliberate fault injection against a deployed environment: for
example making the database briefly unreachable while a warm cache entry is present. That carries
its own risk (a visible outage window, possible audit gaps, a rollback decision if the platform
retries) and needs its own scope, its own risk assessment and its own explicit authorisation. It is
**not** part of the measurement in sections 3 to 6, and nothing here authorises it.

## 9. Required fields in the result report

For each run: run id; date and time with timezone; commit and deployed image identifier; instance
ids and URLs for A and B; how separation was proven; tenant code and tenant id; the identities used;
the database commit timestamp; the suspension response completion time; every poll's send and
completion times; the first 404 completion time; the authoritative response-to-404 number; the
commit-to-404 diagnostic; the stated uncertainty and clock offset; the polling interval; the
observed 404 body shape; and any deviation from this protocol with its reason.

## 10. What a successful run would and would not mean

A successful run would provide deployed evidence for ADM-06 in the environment tested, for the
scenarios listed. It would not pass G-23 by itself: the gate is a reviewer's decision over the whole
package, and this measurement is one input. A failed or inconclusive run is a finding to report,
not a reason to adjust the requirement.

**Nothing here has been executed, and no environment has been touched.**
