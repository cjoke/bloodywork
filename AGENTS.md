This is the `bloodywork` Blood workspace (`workspace.blood` lists `app` and `pkg/*`).

- Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
- Keep each member package's `caps` minimal (pure logic belongs in `caps: []` packages like `bloodywork.compress`).
- Wire concrete host `provide { ... }` layers only in `app/` (`main`) and `test` blocks.
- Run `blood check`, `blood lint`, and `blood test` after edits (all auto-sync disk).
