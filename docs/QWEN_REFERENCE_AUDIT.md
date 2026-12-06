# Qwen stages 1–10 reference audit

The supplied archive identifies itself as unverified AI-generated reference material, not a working application. Its own README says no Qwen SQL, Edge Function, application or setup command was executed as part of extraction.

## Archive-level findings
- Stages 1–2: 61 preserved reference variants across 30 proposed paths. The archive warns that many files have multiple versions, some are partial snippets, the admin and Flutter implementations are incomplete, and the schema enables RLS on only a subset of tables.
- Stages 3–6: 24 file blocks across 23 paths. The archive explicitly warns that chat sends plaintext, the proposed E2EE flow is incomplete, attachments use public URLs, calls do not adequately check membership, and many screens/integrations are placeholders.
- Stages 7–10: 41 file blocks. The archive warns that OTP length checking is not MFA, translation cache lacks RLS, discovery filtering can fail open, Circle RLS risks recursion, Vault public URL/recovery design is incomplete, admin browser mutations are not properly audited, and several tests are placeholders.
- Qwen's `apps/mobile` and `apps/admin` paths conflict with the selected `apps/pearl_mobile` and `apps/pearl_admin` structure.
- Archive extraction/hash checks establish that reference snippets were faithfully extracted; they do not establish compilation, runtime correctness, security or deployment readiness.

## Handling decision
No Qwen code or SQL is copied into the active implementation by default. Use the archive as a feature checklist and design reference only. Reimplement each feature against the architecture and security rules in this repository. Reconcile every database schema and permission before migration.

## Source boundary
The findings above are from the supplied archive's stage README/catalog documentation. This new scaffold is a separate implementation proposal, not a claim that Qwen's original code was fixed or completed.
