# db-test-helpers

A Python test helper library that defines DB state in YAML and provides data seeding and verification.

The core is DB-agnostic; DB-specific operations are handled by adapters.

## Supported Adapters

| DB | Package | Adapter Class |
|---|---|---|
| Firestore | `db-test-helpers-firestore` | `FirestoreAdapter` |
| Firebase Realtime Database | `db-test-helpers-rtdb` | `RtdbAdapter` |
| MongoDB | `db-test-helpers-mongo` | `MongoAdapter` |
| DynamoDB | `db-test-helpers-dynamodb` | `DynamodbAdapter` |
| PostgreSQL | `db-test-helpers-postgres` | `PostgresAdapter` |
| MySQL | `db-test-helpers-mysql` | `MysqlAdapter` |
| SQLite | `db-test-helpers-sqlite` | `SqliteAdapter` |

## Framework Integration

| Framework | Package | Description |
|---|---|---|
| [Tavern](https://taverntesting.github.io/) | `db-test-helpers-tavern` | DB seeding and state verification for YAML-based API tests |

See [tavern-spec.md](docs/tavern-spec.md) for details.

## Installation

```bash
pip install db-test-helpers
```

Install the adapter package for your DB as well.

```bash
# Example: Firestore
pip install db-test-helpers-firestore

# Example: PostgreSQL
pip install db-test-helpers-postgres
```

## Basic Usage

### 1. Define data in YAML

```yaml
# fixtures/seed.yaml
users:
  - __document_id__: "user-1"
    name: "Alice"
    age: 30
  - __document_id__: "user-2"
    name: "Bob"
    age: 25
```

### 2. Seed data (`set_db_data`)

```python
from db_test_helpers.core import set_db_data, Config
from db_test_helpers.firestore import FirestoreAdapter

adapter = FirestoreAdapter(db)
set_db_data(adapter, "fixtures/seed.yaml")
```

`set_db_data` deletes all existing records in the groups defined in the YAML before inserting new data.

### 3. Verify data (`verify_db_data`)

```yaml
# fixtures/expected.yaml
users:
  - __document_id__: "user-1"
    name: "Alice"
    age: "$gt(0)"
  - __document_id__: "user-2"
    name: "Bob"
    age: "$gt(0)"
```

```python
from db_test_helpers.core import verify_db_data

verify_db_data(adapter, "fixtures/expected.yaml")
```

`verify_db_data` compares the actual DB state with the expected values in the YAML and raises an `AssertionError` if they don't match.

### Using Variables

`$var()` allows you to inject values at runtime.

```yaml
# fixtures/seed_with_var.yaml
users:
  - __document_id__: "$var(uid)"
    name: "$var(username)"
    age: 30
```

```python
config = Config(variables={"uid": "test-user-123", "username": "Alice"})

set_db_data(adapter, "fixtures/seed_with_var.yaml", config)
verify_db_data(adapter, "fixtures/expected.yaml", config)
```

## YAML DSL

You can write DSL expressions in the format `$<func>(<args>)` as YAML values.

### `$var(<name>)` - Variable Reference

Available in both `set_db_data` and `verify_db_data`. Replaced with the variable value passed via `Config`. In `verify_db_data`, it performs equality comparison with the resolved value.

```yaml
__document_id__: "$var(uid)"
```

### Matchers (verify only)

Only available in `verify_db_data`. Using them in `set_db_data` raises a `ValueError`. Only `$var()` can be used in `set_db_data`.

| DSL | Description | Example |
|---|---|---|
| `$any()` | Any value (checks existence only) | `$any()` |
| `$eq(<value>)` | Type-strict equality | `$eq(hello)` |
| `$lt(<number>)` | Less than (<) | `$lt(100)` |
| `$gt(<number>)` | Greater than (>) | `$gt(0)` |
| `$not(<matcher>)` | Negation | `$not($eq(admin))` |
| `$and(<m1>,<m2>,...)` | AND (2 or more) | `$and($gt(0),$lt(100))` |
| `$or(<m1>,<m2>,...)` | OR (2 or more) | `$or($eq(active),$eq(pending))` |

Literal arguments are type-inferred in the order `int` -> `float` -> `str`. Use quotes like `$eq("123")` to explicitly treat as a string.

### Matcher Combination Examples

```yaml
users:
  - __document_id__: "$any()"
    name: "$not($eq(Charlie))"
    age: "$and($gt(0),$lt(100))"
    status: "$or($eq(active),$eq(pending))"
```

## Reserved Keys

### `__children__`

The only reserved key in the core. Used to represent hierarchical data structures. Can be nested recursively.

Available for document/hierarchical DBs like Firestore, RTDB, MongoDB, and DynamoDB. Not available for RDB adapters (PostgreSQL, MySQL, SQLite).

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
        - __document_id__: "post-2"
          title: "World"
```

### `__document_id__`

A regular field from the core's perspective. Treated specially as the document ID by Firestore, RTDB, MongoDB, and DynamoDB adapters.

- `set_db_data`: Creates a document with the specified ID. Auto-generated if omitted
- `verify_db_data`: Compared against the actual document ID

Using `__document_id__` with RDB adapters (PostgreSQL, MySQL, SQLite) raises an error.

## Adapter Protocol

The core defines two Protocols.

- **`DatabaseAdapter`** - The base Protocol with 3 methods: `clear_group`, `write_record`, `read_records`
- **`HierarchicalAdapter`** - Extends `DatabaseAdapter` with the `build_child_path` method. Supports hierarchical structures via `__children__`

Firestore, RTDB, MongoDB, and DynamoDB implement `HierarchicalAdapter`. PostgreSQL, MySQL, and SQLite implement only `DatabaseAdapter`.

## Verification Rules

`verify_db_data` verifies using the following rules.

- **Groups**: Only groups defined in the YAML are verified (undefined groups are ignored)
- **Record count**: Only the records defined in the YAML should exist (mismatched count raises an error)
- **Fields**: Only the fields defined in the YAML should exist (extra fields raise an error)
- **Child groups**: Only child groups defined in `__children__` are verified (undefined ones are ignored)

Record matching uses exhaustive permutation search (backtracking), so record order does not matter.

## Running Tests

```bash
# Core tests (no emulator needed)
uv run pytest packages/core/

# Firestore tests (emulator required)
uv run pytest packages/firestore/

# RTDB tests (emulator required)
uv run pytest packages/rtdb/

# PostgreSQL tests (Docker required)
uv run pytest packages/postgres/

# MySQL tests (MySQL required)
uv run pytest packages/mysql/

# Tavern tests (no emulator needed)
uv run pytest packages/tavern/

# All tests
uv run pytest packages/
```

## License

MIT
