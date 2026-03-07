# db-test-helpers

A Python test helper library that defines DB state in YAML and provides data seeding and verification.

The core is DB-agnostic; DB-specific operations are handled by adapters.

## Table of Contents

- [Quick Start](#quick-start)
- [YAML DSL](#yaml-dsl)
- [Reserved Keys](#reserved-keys)
- [Verification Rules](#verification-rules)
- [Supported Adapters](#supported-adapters)
- [Library Integration](#library-integration)
- [License](#license)

## Quick Start

### Installation

```bash
pip install db-test-helpers
```

Install the adapter package for your DB as well.

```bash
pip install db-test-helpers-firestore  # Firestore
pip install db-test-helpers-postgres   # PostgreSQL
```

### Seed data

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

```python
from db_test_helpers.core import set_db_data
from db_test_helpers.firestore import FirestoreAdapter

adapter = FirestoreAdapter(db)
set_db_data(adapter, "fixtures/seed.yaml")
```

`set_db_data` deletes all existing records in the groups defined in the YAML, then inserts the new data.

### Verify data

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
from db_test_helpers.firestore import FirestoreAdapter

adapter = FirestoreAdapter(db)
verify_db_data(adapter, "fixtures/expected.yaml")
# Raises AssertionError if the actual DB state doesn't match
```

### Using variables

Use `$var()` to inject values at runtime.

```yaml
# fixtures/seed_with_var.yaml
users:
  - __document_id__: "$var(uid)"
    name: "$var(username)"
    age: 30
```

```python
from db_test_helpers.core import Config

config = Config(variables={"uid": "test-user-123", "username": "Alice"})
set_db_data(adapter, "fixtures/seed_with_var.yaml", config)
verify_db_data(adapter, "fixtures/expected.yaml", config)
```

## YAML DSL

YAML values can contain DSL expressions in the format `$<func>(<args>)`.

### `$var(<name>)` - Variables

Available in both `set_db_data` and `verify_db_data`. Replaced with the variable value passed via `Config`. In `verify_db_data`, the resolved value is compared for equality.

```yaml
__document_id__: "$var(uid)"
```

### Matchers (verify only)

Only available in `verify_db_data`. Using them in `set_db_data` raises a `ValueError`.

| DSL | Description | Example |
|---|---|---|
| `$any()` | Any value (checks existence only) | `$any()` |
| `$eq(<value>)` | Type-strict equality | `$eq(hello)` |
| `$lt(<number>)` | Less than (<) | `$lt(100)` |
| `$gt(<number>)` | Greater than (>) | `$gt(0)` |
| `$not(<matcher>)` | Negation | `$not($eq(admin))` |
| `$and(<m1>,<m2>,...)` | AND (2 or more) | `$and($gt(0),$lt(100))` |
| `$or(<m1>,<m2>,...)` | OR (2 or more) | `$or($eq(active),$eq(pending))` |

Literal arguments are type-inferred in the order `int` -> `float` -> `str`. Use quotes like `$eq("123")` to explicitly treat the value as a string.

```yaml
# Matcher combination example
users:
  - __document_id__: "$any()"
    name: "$not($eq(Charlie))"
    age: "$and($gt(0),$lt(100))"
    status: "$or($eq(active),$eq(pending))"
```

## Reserved Keys

### `__children__`

The only reserved key in the core. Represents hierarchical data structures and can be nested recursively.

Available for document/hierarchical DBs (Firestore, RTDB, MongoDB, DynamoDB). Not supported by RDB adapters (PostgreSQL, MySQL, SQLite).

```yaml
# fixtures/seed.yaml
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

A regular field from the core's perspective. Treated as the document ID by hierarchical DB adapters (Firestore, RTDB, MongoDB, DynamoDB).

- `set_db_data`: Creates a document with the specified ID. Auto-generated if omitted.
- `verify_db_data`: Compared against the actual document ID.

Not supported by RDB adapters (PostgreSQL, MySQL, SQLite).

## Verification Rules

`verify_db_data` verifies using the following rules:

- **Groups**: Only groups defined in the YAML are verified. Undefined groups are ignored.
- **Record count**: Only the records defined in the YAML should exist. A mismatched count raises an error.
- **Fields**: Only the fields defined in the YAML should exist. Extra fields raise an error.
- **Child groups**: Only child groups defined in `__children__` are verified. Undefined ones are ignored.

Record matching uses exhaustive permutation search (backtracking), so record order does not matter.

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

## Library Integration

### Tavern

The `db-test-helpers-tavern` package integrates with [Tavern](https://taverntesting.github.io/) for YAML-based API testing. It provides DB seeding via a pytest marker and DB verification via Tavern's external function mechanism.

```bash
pip install db-test-helpers-tavern
```

The package is automatically registered as a pytest plugin. No additional configuration is needed.

#### Setup

Override the `_db_configure` fixture in your `conftest.py` to register adapters:

```python
import sqlite3
from pathlib import Path
import pytest
from db_test_helpers.tavern import configure, reset
from db_test_helpers.sqlite import SqliteAdapter

@pytest.fixture(scope="session")
def sqlite_conn():
    conn = sqlite3.connect(":memory:")
    yield conn
    conn.close()

@pytest.fixture
def _db_configure(sqlite_conn):
    reset()
    configure(
        adapter=SqliteAdapter(sqlite_conn),
        base_path=Path(__file__).parent,
    )
    yield
    reset()
```

#### DB seeding (`db_seed` marker)

Use the `db_seed` marker in your Tavern YAML to seed data before test execution:

```yaml
test_name: Create user test
marks:
  - db_seed:
      - files:
          - seed/users.yaml
        variables:          # optional
          uid: "test-user-123"
stages:
  - name: Create a user
    request:
      url: "{host}/users"
      method: POST
      json:
        name: Alice
    response:
      status_code: 201
```

#### DB verification (`verify_db`)

Use `verify_db` as a Tavern external function to verify DB state after a stage:

```yaml
stages:
  - name: Create a user
    request:
      url: "{host}/users"
      method: POST
      json:
        name: Alice
    response:
      status_code: 201
      verify_response_with:
        function: db_test_helpers.tavern:verify_db
        extra_kwargs:
          files:
            - expected/users_after_create.yaml
          variables:        # optional
            uid: "test-user-123"
```

#### Mid-stage DB seeding (`setup_db`)

Use `setup_db` to re-seed the DB between stages:

```yaml
response:
  status_code: 200
  verify_response_with:
    function: db_test_helpers.tavern:setup_db
    extra_kwargs:
      files:
        - seed/additional_data.yaml
```

#### Multiple adapters

When using multiple DBs, register named adapters and specify the `adapter` key:

```python
@pytest.fixture
def _db_configure(firestore_client, pg_conn):
    reset()
    configure(
        adapters={
            "firestore": FirestoreAdapter(firestore_client),
            "postgres": PostgresAdapter(pg_conn),
        },
        base_path=Path(__file__).parent,
    )
    yield
    reset()
```

```yaml
marks:
  - db_seed:
      - adapter: firestore
        files:
          - seed/users.yaml
      - adapter: postgres
        files:
          - seed/products.yaml
```

## License

MIT
