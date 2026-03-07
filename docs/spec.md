# db-test-helpers Specification

## Overview

A test helper library that defines DB state in YAML and provides data seeding and verification.
The core is DB-agnostic. DB-specific operations are handled by adapters.

```python
from db_test_helpers.core import set_db_data, verify_db_data, Config
from db_test_helpers.firestore import FirestoreAdapter

adapter = FirestoreAdapter(db)
config = Config(variables={"uid": "test-user-123"})

set_db_data(adapter, "fixtures/seed.yaml", config)
verify_db_data(adapter, "fixtures/expected.yaml", config)
```

---

## YAML Format

### Basic Structure

```yaml
<group>:
  - <field>: <value>
```

Group names are keys, and arrays of records are values.

```yaml
users:
  - __document_id__: "user-1"
    name: "Alice"
    age: 30
  - __document_id__: "user-2"
    name: "Bob"
    age: 25
```

### Value Types

| YAML | Type |
|---|---|
| `"text"` | string |
| `123` | integer |
| `1.5` | float |
| `true` / `false` | boolean |
| `null` | null |
| `[a, b, c]` | array |
| nested mapping | map |

Type conversion (e.g., ISO 8601 string -> timestamp) is handled by the adapter.

### Child Groups (__children__)

Represented using the `__children__` key. Can be nested recursively.
The only reserved key in the core. Not included in record fields.

```yaml
users:
  - __document_id__: "user-1"
    name: "Alice"
    __children__:
      posts:
        - __document_id__: "post-1"
          title: "Hello"
          __children__:
            comments:
              - __document_id__: "comment-1"
                body: "Nice post!"
```

`__document_id__` is a regular field from the core's perspective. The Firestore adapter treats it specially.

---

## DSL

You can write strings in the format `$<func>(<args>)` as YAML values.

### Variable `$var(<name>)`

Available in both set and verify. References a variable passed via config.

- **On set**: Replaced with the resolved value before insertion
- **On verify**: Equality comparison with the resolved value

```yaml
users:
  - __document_id__: "$var(uid)"
    name: "Alice"
```

```python
config = Config(variables={"uid": "abc-123"})
set_db_data(adapter, "seed.yaml", config)
```

Referencing an undefined variable raises an error.

### Matchers (verify only)

Only available in verify YAML. When written in set YAML, they are inserted as literal strings.

| DSL | Description | Example |
|---|---|---|
| `$any()` | Any value (checks existence only) | `$any()` |
| `$eq(<value>)` | Type-strict equality | `$eq(hello)` |
| `$lt(<number>)` | < | `$lt(100)` |
| `$gt(<number>)` | > | `$gt(0)` |
| `$not(<matcher>)` | Negation | `$not($eq(admin))` |
| `$and(<m1>,<m2>,...)` | AND (2 or more) | `$and($gt(0),$lt(100))` |
| `$or(<m1>,<m2>,...)` | OR (2 or more) | `$or($eq(active),$eq(pending))` |

- **On set**: `$any()` is converted to None (adapter auto-generates). Others are inserted as literal strings
- **On verify**: All DSL expressions are active

Literal arguments are type-inferred in the order `int` -> `float` -> `str`.
Use quotes like `$eq("123")` to explicitly treat as a string.

---

## DatabaseAdapter Protocol

```python
class DatabaseAdapter(Protocol):
    def clear_group(self, group: str, parent_path: str) -> None: ...
    def write_record(self, group: str, parent_path: str,
                     data: dict[str, Any]) -> dict[str, Any]: ...
    def read_records(self, group: str, parent_path: str) -> list[dict[str, Any]]: ...
    def build_child_path(self, parent_path: str, group: str,
                         record: dict[str, Any]) -> str: ...
```

- `clear_group`: Delete all records in the group
- `write_record`: Write a record and return the actually stored data
- `read_records`: Read all records in the group
- `build_child_path`: Build the parent path for a child group

---

## Verification Rules

### Group Level

Only groups defined in the YAML are verified. Undefined groups are ignored.

### Record Level: Strict Match

Only the records defined in the YAML should exist. Mismatched count raises an error.

Record matching uses exhaustive permutation search (backtracking).

### Field Level: Strict Match

Only the fields defined in the YAML should exist (extra fields raise an error).
Use `$any()` for fields whose values don't matter but should exist.

### Child Groups

Only child groups defined in `__children__` are verified.
Undefined child groups are ignored.

### On Failure

Raises an `AssertionError` with a message containing the field path.

---

## API

### Config

```python
@dataclass
class Config:
    variables: dict[str, object] = field(default_factory=dict)
```

### set_db_data

```python
def set_db_data(adapter: DatabaseAdapter, filepath: str | Path, config: Config | None = None) -> None
```

Reads the YAML and seeds data via the adapter.
All existing records in the groups defined in the YAML are deleted before insertion.

### verify_db_data

```python
def verify_db_data(adapter: DatabaseAdapter, filepath: str | Path, config: Config | None = None) -> None
```

Reads the YAML and verifies the DB state via the adapter.
