The refactoring standard: one line per choice, its reason and the issue it came from. `check-it`'s refactoring reviewer reads it; `ask-it` adds a line only where the person keeps it.

- A variable that holds an FFI binding group is named for the group, not for one DLL it opens: the watch group also holds kernel32 calls (#54).
- Private helpers take a binding group as a parameter rather than reading the module's lazy final, as `windows_cert_store` passes `wincrypt`: it matches the existing pattern (#54).
