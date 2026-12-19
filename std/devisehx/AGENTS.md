# DeviseHx Agent Rules

Scope: `std/devisehx/**`, and the DeviseHx inventory and adoption code in `lib/`. These rules add to the root `AGENTS.md`, `std/AGENTS.md`, and `std/rails/AGENTS.md`; read those first.

- DeviseHx specifically is a companion layer, not an auth runtime. Devise/Warden/Rails/Bundler own runtime authentication, mappings, helpers, routes, mailers, migrations, and generators; RailsHx owns typed scope contracts, deterministic inventory, compile-time validation, HHX helpers, route/helper extern consumption, and app-local or reusable Haxe facades. Keep route helper names authoritative from `rails routes`, model module/schema checks fail-closed, `current` nullable by default, `currentRequired` guarded or explicitly runtime-checked, and unsafe Warden/custom-module/dynamic-route seams loudly named and absent from canonical examples. Follow `docs/railshx-devisehx-design.md` before implementing DeviseHx work.
