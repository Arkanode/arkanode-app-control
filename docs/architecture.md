# Architecture

The [console](../apps/admin/README.md) publishes data through Supabase. The [SDK](../packages/arkanode_app_control/README.md) reads published rows directly. Closing the console leaves mobile checks operational.

```mermaid
flowchart TD
  A["macOS console"] -->|"Sign in"| B["Supabase Auth"]
  A -->|"Authenticated change or restore"| C["Public RPC"]
  C --> D{"App grant and current revision?"}
  D -->|"No"| E["Reject and refresh preview"]
  D -->|"Yes"| F["One database transaction"]
  F --> G["Published rows"]
  F --> H["Private history"]
  G -->|"Public read"| I["Mobile SDK"]
  I --> J["Dart decision"]
  J --> K["AppControlGate or host UI"]
```

## Trust boundaries

The SDK uses a publishable key independently of the host session. Published text is public across apps in that project. The app ID and platform select content. They do not authenticate readers. Only publish information intended for public display.

The [database contract](../supabase/migrations/20261217193700_app_control_v1.sql) grants read access to published rows, hides expired maintenance and restricts writes to authenticated operations with an app grant. An app grant covers both platforms. Internal functions check scope and serialize changes per item. The server records the actor, time and revision. A failed audit write rolls back the content change. A restore validates the original target and current revision and adds a history entry. [Translated publications](../supabase/migrations/20261217213411_localized_content.sql) keep all languages in that revision.

## Mobile decisions

[Retrieval and device services](../packages/arkanode_app_control/lib/src/io.dart) supply the [controller](../packages/arkanode_app_control/lib/src/controller.dart) with independent feature data, build and local records. Successful empty results clear individual cache entries. On failure each valid entry survives until its own expiry. The [Dart evaluator](../packages/arkanode_app_control/lib/control_core.dart) also powers the console preview.

The order is maintenance, required update, What’s New, recommended update, then announcement. Expiry and store return trigger reevaluation. Translation selection changes the copy only. Dismissals follow publication IDs, release notes follow upgrades and deferrals last for the session.

The [gate](../packages/arkanode_app_control/lib/src/gate.dart) owns access for default views and custom builders. A [direct integration](../packages/arkanode_app_control/INTEGRATION.md) must enforce decisions and report presentation and dismissal. Server-side restrictions remain the host service’s responsibility.
