# Agentforce LWC Picker — Engineer Handoff

**Status:** Architecture validated end-to-end **except** the final LWC render step in MIAW. Action invocation, Apex execution, and CLT wiring all work. The LWC card does not appear in the customer's chat window. Active investigation: V2 Embedded Service Deployment configuration / Custom UI Components allow-list.

**Branch:** `claude/google-meet-event-flow-Mu1tu` (uncommitted work — see "Uncommitted changes" section).
**Target org:** UAT alias `UAT` → `dtroutner@1800accountant.com.uat` (org `00DVA00000BVbPx2AL`).
**Today's date:** 2026-05-26.

---

## 1. The original problem (now sidelined as out of scope)

Madison v9 (the production scheduling Agentforce agent) **fabricates appointment confirmations**: tells customers "you're all set" without actually creating an Event. Verified against two prod MessagingSessions:
- `0MwRm00000IxG88KAF` (Kenneth, claimed May 22 2026 3 PM ET with "Lloyd")
- `0MwRm00000IxcN3KAJ` (Edward, claimed May 22 2026 1 PM EST with "Tracey G")

`SELECT Id FROM Event WHERE WhoId IN (...) AND CreatedDate >= 2026-05-22T00:00:00Z` returns **zero rows** for both. Madison's `Set_Appointment` action was never called; the LLM hallucinated confirmations under conversational pressure.

The plan was: replace free-form date/time text negotiation with a **deterministic UI picker** (`appointmentPicker` LWC inside Madison's MIAW conversations). The picker would commit appointments directly via Apex, removing the LLM's opportunity to fabricate.

**Where the work has actually stalled:** the LWC won't render inline in MIAW. Until we solve LWC-in-MIAW rendering, the Madison fix can't ship.

---

## 2. Current investigation: minimal CLT test bundle (`LWC_Display`)

We built a stripped-down test agent ("LWC Display") whose only job is to prove a Custom Lightning Type backed LWC can render inline in MIAW. If this minimal case works, Madison's picker is a config fix; if it doesn't, we have evidence for a different architecture (Link card → Experience Cloud picker page → Apex write-back).

### Test agent behavior

- Asks: *"What's your favorite football team?"*
- User answers with text (e.g. `BYU`)
- Agent invokes `Display_Favorite_Team` (CLT-typed output) → `teamDisplay` LWC should render inline
- Alternative path: user types `editor` → agent invokes `Pick_Favorite_Team` with required CLT input → `teamInput` LWC should render inline for user to fill
- Default: if no team supplied, LWC shows `"Go Sports"`

### Component inventory (as of handoff)

All deployed to UAT.

| File | Purpose | State |
|---|---|---|
| [classes/FavoriteTeam.cls](force-app/main/default/classes/FavoriteTeam.cls) | CLT-backing Apex (`@JsonAccess` + `@AuraEnabled String teamName`) | Deployed |
| [classes/DisplayTeamAction.cls](force-app/main/default/classes/DisplayTeamAction.cls) | Invocable for renderer path. Response now has 1 `@InvocableVariable team: FavoriteTeam` only | Deployed |
| [classes/PickTeamAction.cls](force-app/main/default/classes/PickTeamAction.cls) | Invocable for editor path. Required CLT input | Deployed |
| [lwc/teamDisplay/](force-app/main/default/lwc/teamDisplay/) | Renderer LWC. Target `lightning__AgentforceOutput` + `<sourceType name="c__FavoriteTeam"/>` + `@api value` | Deployed (latest version uses `<sourceType>` per reference repo) |
| [lwc/teamInput/](force-app/main/default/lwc/teamInput/) | Editor LWC. Target `lightning__AgentforceInput` + `<targetType name="c__FavoriteTeam"/>` | Deployed |
| [lightningTypes/FavoriteTeam/](force-app/main/default/lightningTypes/FavoriteTeam/) | CLT bundle. `schema.json` + `enhancedWebChat/{editor,renderer}.json` + `lightningDesktopGenAi/{editor,renderer}.json` | Deployed |
| [genAiFunctions/Display_Favorite_Team/](force-app/main/default/genAiFunctions/Display_Favorite_Team/) | Registers `DisplayTeamAction` for agent use. Required for Agentforce to recognize the action in its picklist | Deployed |
| [genAiFunctions/Pick_Favorite_Team/](force-app/main/default/genAiFunctions/Pick_Favorite_Team/) | Registers `PickTeamAction` | Deployed |
| [aiAuthoringBundles/LWC_Display/LWC_Display.agent](force-app/main/default/aiAuthoringBundles/LWC_Display/LWC_Display.agent) | Agent script. Subagent `Team_Test_Topic` with both actions. Includes user-added `connection customer_web_client:` + `modality voice:` blocks | Deployed; user has activated a v2 of the agent in UAT (see "Open items" — needs another activation after the latest deploy) |
| [permissionsets/LWC_Display_Guest_Access.permissionset-meta.xml](force-app/main/default/permissionsets/LWC_Display_Guest_Access.permissionset-meta.xml) | Grants `FavoriteTeam`, `DisplayTeamAction`, `PickTeamAction` Apex class access to the ESW site guest user | Deployed + assigned to `ESW_LWC_Test_1779662105094 Site Guest User` (Id `005VA00000diF05YAE`) |
| [profiles/Einstein Agent User.profile-meta.xml](force-app/main/default/profiles/Einstein%20Agent%20User.profile-meta.xml) | Modified to add: `FavoriteTeam`, `DisplayTeamAction`, `PickTeamAction`, `AppointmentSlot` classAccesses + `MessagingSession.Scheduler_Requested_Team__c` field read | Deployed |
| [flows/Route_to_LWC_Display.flow-meta.xml](force-app/main/default/flows/Route_to_LWC_Display.flow-meta.xml) | Minimal omni-channel routing flow. Routes MIAW conversations to BotDefinition `0XxVA0000003oY90AI` (LWC_Display) via queue `00GPJ000007P7tW2AS` (Client Care Messages) | Deployed |

### Salesforce-side runtime state

- **Embedded Service Deployment:** `ESW_LWC_Test_1779662105094` (Setup → Embedded Service Deployments)
- **Currently on Enhanced Chat V2** (user flipped the "Switch to V2" button)
- **Hosting site:** Existing Experience Cloud site named **Fulfillment**
- **Guest user:** `ESW_LWC_Test_1779662105094 Site Guest User` (`005VA00000diF05YAE`, profile `ESW_LWC_Test_1779662105094 Profile` Id `00eVA000008qaFhYAI`)
- **Permission set assignment:** `LWC_Display_Guest_Access` (`0PSVA000004WkOn4AK`) assigned to that guest user → assignment Id `0PaVA00000Rqa9W0AR`

### What the trace proves works

Latest MIAW trace (session ~`019e5c2b-7bbe-7507-880f-...` on 2026-05-24, agent v2):
1. ✅ LLM invokes `Display_Favorite_Team` with the team name extracted from user input
2. ✅ Action's Apex executes cleanly (~200ms, no errors)
3. ✅ Agent posts text response (*"There you go!"*)
4. ❌ **LWC card does NOT render in the chat UI** — only text appears

So: agent → action → Apex chain is correct end-to-end. The break is exclusively in the **MIAW client's rendering of the CLT-typed output**.

---

## 3. Reference repository (works in MIAW per user)

[`achalon-salesforce/agentforce-lwc-output`](https://github.com/achalon-salesforce/agentforce-lwc-output) — Salesforce-engineer reference implementation of a CLT-backed LWC for Agentforce. **User asserts this 100% works in MIAW.**

### Key files (read all of them; they're the canonical pattern)

- `force-app/main/default/lwc/packageTrackingMap/packageTrackingMap.js-meta.xml` — uses **`<sourceType name="c__PackageTracking"/>`** in the AgentforceOutput targetConfig (NOT `<property>` lists, NOT `<targetType>`)
- `force-app/main/default/lwc/packageTrackingMap/packageTrackingMap.js` — uses `@api value;` (whole CLT object) and a getter that handles both `this.value?.packageInfo || this.value || {}` shapes
- `force-app/main/default/lightningTypes/PackageTracking/schema.json` — `"lightning:type": "@apexClassType/c__PackageTracking"`
- `force-app/main/default/lightningTypes/PackageTracking/lightningDesktopGenAi/renderer.json` — **only** `lightningDesktopGenAi/`, no `enhancedWebChat/` folder
- `force-app/main/default/classes/PackageTracking.cls` — `@JsonAccess(serializable='always' deserializable='always')`, fields are all `@AuraEnabled`
- `force-app/main/default/classes/PackageTrackingAgent.cls` — Response class has **exactly one** `@InvocableVariable` of CLT type (`global PackageTracking packageInfo`)
- `force-app/main/default/genAiFunctions/Get_Package_Tracking/output/schema.json` — `"lightning:type": "c__PackageTracking"` (no `@apexClassType/` prefix in source — the org normalizes both forms)
- `force-app/main/default/permissionsets/PackageTrackingAccess.permissionset-meta.xml` — grants only the 2 Apex classes
- **No `.agent` file** — the agent was built in Setup UI

### Notable absences in the reference

- No `enhancedWebChat/` channel folder for the CLT (only `lightningDesktopGenAi/`). Worth investigating: does that mean `lightningDesktopGenAi/` is the canonical folder used for MIAW V2 too, and `enhancedWebChat/` is dead-name from older docs? Or does the user have V2's MIAW falling back to `lightningDesktopGenAi/` when no `enhancedWebChat/` exists?
- No `.agent` file. Setup-UI-built agents may not need it for action wiring.
- No multi-field Response (single CLT-typed field only).
- No editor path tested — reference only demonstrates output/renderer. The Madison picker uses the editor path (`lightning__AgentforceInput` + required CLT input), which is NOT covered by this reference.

---

## 4. Architectural decisions made (sticky, don't redo)

### Decisions confirmed by evidence

1. **CLT support requires Enhanced Chat V2.** Official feature comparison row "Custom Lightning Types: V1=N, V2=Y". User has flipped the deployment to V2.
2. **GenAiFunction registration is mandatory.** Agents reject `source: "Pick_Favorite_Team"` with "bad value for restricted picklist field" if there's no `GenAiFunction` record naming the developer name. Apex `@InvocableMethod` alone is not enough.
3. **The `@apexClassType/` prefix on `lightning:type` is metadata-normalized.** Both `c__FavoriteTeam` and `@apexClassType/c__FavoriteTeam` are accepted in `lightning:type` values; the org stores the prefixed form. Not a fix.
4. **`lightning__AgentforceOutput` doesn't accept `<targetType>` in targetConfig** (deploy errors with "tag isn't supported"). Use `<sourceType>` for outputs. `<targetType>` is for `lightning__AgentforceInput`.
5. **MIAW LWC rendering happens in the customer's browser** in the **site guest user** context. The Einstein Agent User profile alone is not sufficient — the guest user needs Apex class access to the CLT-backing class.
6. **The deterministic-`run` Agent Script pattern bypasses CLT editor rendering.** Editor LWCs only render when the LLM proposes a tool call with a missing required CLT input — the runtime intercepts at the tool-call boundary. A scripted `run @actions.X` calls Apex directly with no UI render.

### Decisions to be skeptical of (we've flipped these multiple times)

7. **The `lightningSnapin__ChatMessage` target.** Agentforce-vibes auto-suggested adding this. It's for the legacy Service Cloud Chat product, NOT MIAW. It didn't help. The reference repo does NOT use it. Don't add it back unless documentation confirms a specific need.
8. **Multi-field Apex `Response` classes.** Reference uses single-field Response (just the CLT). We had `team + message` initially. Just simplified to single field but render still didn't fix in MIAW. May or may not have been the issue. Worth keeping single-field anyway because it matches the reference exactly.
9. **`enhancedWebChat/` vs `lightningDesktopGenAi/` channel folders.** We have both. Reference has only `lightningDesktopGenAi/`. The Salesforce docs page `developer.salesforce.com/docs/einstein/genai/guide/lightning-types-custom.html` lists `enhancedWebChat` as "Agentforce Service agent via Enhanced Chat v2" but the reference repo (which the user says works in MIAW) doesn't use that folder. Open question.

---

## 5. Things we tried that DID NOT fix the render in MIAW

Listed so the next engineer doesn't repeat them. Each was deployed and tested.

| Attempt | Result |
|---|---|
| LLM-driven `Book_Appointment_via_Picker` invocation (original Madison architecture) | LLM didn't reliably pick the action; even when it did, picker didn't render |
| Deterministic `run @actions.Book_Appointment_via_Picker` from `instructions: ->` | Action fires, but CLT editor never renders. Bypasses tool-call interception. |
| `selectedSlot` / `team` marked `is_required: False` at `.agent` level | Runtime doesn't intercept missing-input → no editor render |
| `selectedSlot` / `team` marked `is_required: True` at `.agent` level + `with selectedSlot = ...` placeholder | Linter satisfied; LLM invokes; action still runs with null selectedSlot; no editor render |
| Adding `lightningSnapin__ChatMessage` target to the LWC | Harmless but useless — wrong product mechanism |
| Removing `@apexClassType/` prefix from GenAiFunction output schema | Org normalizes back to prefixed form; no effect |
| Adding `AppointmentSlot` / `FavoriteTeam` Apex class access to Einstein Agent User profile | Necessary but not sufficient |
| Creating `LWC_Display_Guest_Access` perm set, assigning to guest user | Necessary but not sufficient |
| Switching deployment to V2 (Enhanced Chat V2) | Necessary but not sufficient — render still failed |
| Changing renderer LWC's `targetConfig` from `<property>` list to `<sourceType name="c__FavoriteTeam"/>` + `@api value` | Matches reference repo; render still failed |
| Simplifying Apex `Response` to single CLT-typed `@InvocableVariable` (no `message` field) | Matches reference repo; **not yet tested** (deployed but agent needs re-activation) |

---

## 6. What to do next (in order)

### Immediate (5 min)

1. **Activate the latest LWC_Display agent version.** Last deploy created a new draft (timestamped 2026-05-26). Agentforce Studio → LWC Display → commit + activate.

2. **Test in Agentforce Builder Live Test Mode FIRST.** That's Lightning Experience desktop — the channel `lightningDesktopGenAi/renderer.json` targets. If the LWC doesn't render here, the issue is NOT MIAW-specific.
   - Type `Lakers` → expect `teamDisplay` LWC card inline
   - Type `editor` → expect `teamInput` form inline

### If Live Test Mode works but MIAW doesn't (15 min)

3. **Audit the V2 deployment for a Custom UI Components / allow-list.** Setup → Embedded Service Deployments → `ESW_LWC_Test_1779662105094`. After V2 switch there should be a section that lets you register LWCs explicitly. Add `c/teamDisplay` and `c/teamInput`. The reference repo's deployment may have an analogous registration.
4. **Confirm the embed snippet on the Experience Cloud page was regenerated after V2 switch.** V2 uses a different `<script>` than V1. If the page is still loading the V1 runtime, no V2 features (including CLT) will work.
5. **Disable Adaptive Response Formats** on the V2 deployment if enabled — official docs flag this as causing render issues in V2.

### If Live Test Mode also fails (30 min)

6. **Deploy the reference repo (`achalon-salesforce/agentforce-lwc-output`) to UAT as-is**, create the agent in Setup UI (no `.agent` file), test it in the same MIAW deployment.
   - If reference works in your org but `LWC_Display` doesn't → we have a 1:1 diff to debug. Most likely culprits remaining: the `.agent` file overriding GenAiFunction schemas, or `complex_data_type_name` in the `.agent` file's input/output declarations being wrong.
   - If reference also doesn't work in your org → org-level missing feature/license. Open a Salesforce support case with the reference bundle as a reproducer.

### Once LWC_Display renders end-to-end

7. **Apply the same fix pattern to `appointmentPicker` for Madison.** The picker is an **editor** (input), not a renderer. So the structural fix is slightly different:
   - Keep `lightning__AgentforceInput` target
   - Keep `<targetType name="c__AppointmentSlot"/>` (correct for inputs)
   - Change `@api` props to receive whole CLT object via single `@api value` if needed (verify by comparison to whichever editor-path LWC ends up working)
   - Confirm GenAiFunction registration `Book_Appointment_via_Picker` exists and the input schema matches
   - Add `AppointmentSlot` class access to whichever profile / guest user the production MIAW deployment uses

---

## 7. Madison-specific state (what's deployed to UAT but not production)

The Madison-specific bundle [`Madison_1800Accountant_v10`](force-app/main/default/aiAuthoringBundles/Madison_1800Accountant_v10/Madison_1800Accountant_v10.agent) has had multiple iterations of the picker integration. Current state:

- `Book_Appointment_via_Picker` action is **LLM-callable in `reasoning.actions`** (not deterministic-run)
- `selectedSlot` input is `is_required: True` + `is_user_input: True`, wired with `with selectedSlot = ...`
- Strong topic instructions force LLM invocation
- `before_reasoning` auto-sets `TID` from `Scheduler_Requested_Team` (using `is not None` null check)
- Phase 2 (TID determination) fires when team is null, asks for type, calls `Set_TID`
- Phase 3 (invoke picker) fires when TID is set
- Madison-side test in MIAW: LLM correctly invokes the action with all inputs populated; picker doesn't render (same root cause as LWC_Display)

The Madison work is **paused** until the LWC_Display test confirms whether MIAW CLT rendering works in this org at all.

The original Madison `.agent` ([Madison_1800Accountant.agent](force-app/main/default/aiAuthoringBundles/Madison_1800Accountant/Madison_1800Accountant.agent)) is also in the repo with similar but not identical structure. v10 was created as a parallel sibling.

---

## 8. Test infrastructure

### Permission set assignments

| User | Permission Set | Purpose |
|---|---|---|
| `EinsteinServiceAgent Madison` (`005PJ000003Yr9pYAC`) | `Scheduler_API_Callouts`, `NextGen_1bYVA0000000qoD2AQ_Permissions`, others | Agent runtime |
| `ESW_LWC_Test_1779662105094 Site Guest User` (`005VA00000diF05YAE`) | `LWC_Display_Guest_Access` | MIAW client (LWC rendering context) |

### Useful queries

```sql
-- Verify LWC_Display agent is active
SELECT Id, DeveloperName, MasterLabel FROM BotDefinition WHERE DeveloperName='LWC_Display'

-- Confirm guest user has perm set
SELECT PermissionSet.Name FROM PermissionSetAssignment WHERE AssigneeId='005VA00000diF05YAE'

-- After MIAW test, find recent ConversationEntry traces
SELECT Id, EntryType, ActorType, Message FROM ConversationEntry
WHERE ConversationId IN (SELECT ConversationId FROM MessagingSession ORDER BY StartTime DESC LIMIT 1)
ORDER BY Seq ASC
```

### `sf` CLI patterns used

```bash
# Deploy this whole bundle to UAT
sf project deploy start --target-org UAT --source-dir force-app/main/default/aiAuthoringBundles/LWC_Display --ignore-conflicts

# Retrieve current org state for comparison
sf project retrieve start --target-org UAT --metadata "LightningComponentBundle:teamDisplay"

# Direct guest user perm set assignment
sf data create record --target-org UAT --sobject PermissionSetAssignment \
  --values "AssigneeId=005VA00000diF05YAE PermissionSetId=0PSVA000004WkOn4AK"
```

---

## 9. Uncommitted changes on current branch

Branch `claude/google-meet-event-flow-Mu1tu` has significant uncommitted work. Highlights:

**Modified:**
- `force-app/main/default/classes/SchedulerApiController.cls`
- `force-app/main/default/flows/Route_to_Madison.flow-meta.xml`
- `force-app/main/default/permissionsets/Scheduler_API_Callouts.permissionset-meta.xml`
- `force-app/main/default/profiles/Einstein Agent User.profile-meta.xml`
- `force-app/main/default/profiles/{API User, Admin, System Admin}.profile-meta.xml`
- `force-app/main/default/objects/Event/validationRules/Cant_Update_Assigned_To.validationRule-meta.xml`

**Untracked (new):**
- `force-app/main/default/aiAuthoringBundles/{LWC_Display, Madison_1800Accountant, Madison_1800Accountant_v10, Calendar_Test, ...}/`
- `force-app/main/default/classes/{AppointmentSlot, AppointmentSelection, AppointmentPickerController, BookAppointmentAction, BuildAppointmentSelection, DisplayTeamAction, PickTeamAction, FavoriteTeam, SendSchedulerCard, AgentforceOptimizeService}.cls` (+ test classes)
- `force-app/main/default/lwc/{appointmentPicker, teamDisplay, teamInput}/`
- `force-app/main/default/lightningTypes/{AppointmentSlot, AppointmentSelection, FavoriteTeam}/`
- `force-app/main/default/genAiFunctions/{Book_Appointment_via_Picker, Display_Favorite_Team, Pick_Favorite_Team}/`
- `force-app/main/default/permissionsets/LWC_Display_Guest_Access.permissionset-meta.xml`
- `force-app/main/default/flows/Route_to_LWC_Display.flow-meta.xml`
- `APPOINTMENT_PICKER_PATH_A_IMPLEMENTATION.md` (earlier planning doc)

Note: `Madison_1800Accountant_v10/` is the active parallel-sibling Madison bundle. `Madison_1800Accountant/` (v9) was modified once but is now stale relative to v10's deterministic-run-removal commits.

Some files (`AppointmentSelection.cls`, `BuildAppointmentSelection.cls`, `lightningTypes/AppointmentSelection/`) are orphans from an earlier abandoned iteration and can be deleted once the picker work concludes.

---

## 10. Critical references / sources

### Working reference
- [github.com/achalon-salesforce/agentforce-lwc-output](https://github.com/achalon-salesforce/agentforce-lwc-output) — user-asserted-working CLT+LWC in MIAW (Salesforce engineer's example)

### Salesforce docs (helpful)
- [Custom Lightning Types | Agentforce Developer Guide](https://developer.salesforce.com/docs/einstein/genai/guide/lightning-types-custom.html)
- [Compare Enhanced Chat v1 to Enhanced Chat v2](https://help.salesforce.com/s/articleView?id=service.enhanced_chat_feature_comparison.htm) — confirms V2 is required for CLT
- [Switch to Enhanced Chat v2](https://help.salesforce.com/s/articleView?id=service.enhanced_chat_v2_setup.htm) — V2 switch procedure
- [Enhance the Agent UI with Custom LWCs and Lightning Types (2025 blog)](https://developer.salesforce.com/blogs/2025/07/enhance-the-agent-ui-with-custom-lwcs-and-lightning-types)
- [How to use Custom Lightning Types in Agentforce Service Agents (Salesforce Diaries, Part 1)](https://salesforcediaries.com/2025/11/23/how-to-use-custom-lightning-types-in-agentforce-service-agents-1/) — confirms `LightningTypeBundle` is API 64.0+, "Switch to V2" needed
- [SFMC Tips #229: How to Switch the Service Agent Enhanced Chat to v2](https://medium.com/@marketingcloudtips/sfmc-tips-229-agentforce-how-to-switch-the-service-agent-enhanced-chat-to-v2-1893565bf813)

### YouTube
- ["Enhance the Agent UI with Custom LWCs and Lightning Types | Agentforce Decoded"](https://www.youtube.com/watch?v=qOOXx1VQE68) — user referenced; we couldn't extract the transcript via WebFetch

---

## 11. Hand-off checklist

Before picking up:

- [ ] Read sections 2, 3, 4, 5, 6 of this doc top-to-bottom
- [ ] Open the reference repo and compare side-by-side with `lwc/teamDisplay/` and `classes/DisplayTeamAction.cls`
- [ ] Confirm the deployment is on V2 (Setup → Embedded Service Deployments → `ESW_LWC_Test_1779662105094` — should show "Switch to V1" button = currently V2)
- [ ] Confirm the latest LWC_Display agent version is activated (Agentforce Studio → LWC Display → activated version timestamp ≥ 2026-05-26)
- [ ] Run the immediate test (section 6, step 2): Live Test Mode → type `Lakers` → record what renders

When stuck:
- Pull the latest agent state from UAT before assuming local files match (`sf project retrieve start --target-org UAT --metadata "AiAuthoringBundle:LWC_Display"`)
- The user (Drew, `dtroutner@1800accountant.com.uat`) has made manual edits in the org's Agent Builder UI multiple times. Their edits are the source of truth; pulled state may differ from what's in this repo.
- The `connection customer_web_client:` and `modality voice:` blocks in `.agent` were added by user. They're orthogonal to the CLT render problem but should be preserved.

---

## 12. Quick anti-patterns reference

Don't:
- Add `lightningSnapin__ChatMessage` target (wrong product mechanism)
- Use deterministic `run` for actions that need editor LWC rendering (bypasses CLT)
- Mark CLT input `is_required: False` and expect editor to render (it won't)
- Use `<targetType>` inside `lightning__AgentforceOutput` targetConfig (deploy error)
- Use `<property>` lists inside `lightning__AgentforceOutput` targetConfig if the LWC is a CLT renderer (use `<sourceType>`)
- Edit the agent in both Builder UI and `.agent` file without pulling state first
- Test renderer behavior in MIAW without first verifying it works in Live Test Mode

Do:
- Always test Live Test Mode first
- Pull current org state before editing `.agent` files
- Use `<sourceType>` for output targetConfigs, `<targetType>` for input targetConfigs
- Register every `@InvocableMethod` Apex action as a `GenAiFunction` before referencing it from an agent
- Match reference repo patterns exactly when stuck (Apex Response class, LWC `@api value`, etc.)
