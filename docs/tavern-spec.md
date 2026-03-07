# db-test-helpers-tavern Specification

## Overview

A helper package that integrates Tavern (a YAML-based API testing framework) with db-test-helpers.
Enables easy DB seeding (`set_db_data`) and DB state verification (`verify_db_data`) within Tavern tests.

The integration uses **External functions + pytest custom markers**.
It depends only on Tavern's stable public API (`verify_response_with`) and pytest's standard features (custom markers), without relying on internal plugin APIs.

> **Note**: To pass the `db_seed` marker through Tavern's YAML schema validation, the plugin patches the Tavern internal API (`tavern._core.schema`) on a best-effort basis. If the patch fails, core functionality is not affected (warning only).

```yaml
# Tavern test YAML
test_name: Create user test
marks:
  - db_seed:
      - files:
          - seed/users.yaml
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
```

---

## Installation

```bash
pip install db-test-helpers-tavern
```

Automatically registered as a pytest plugin via entry_points on package installation.
The `db_seed` marker becomes available without additional configuration.

---

## Setup

### configure() / reset()

Register adapters before test execution. `configure()` can only be called once; subsequent calls raise an error.
Calling `reset()` clears the registration state, allowing `configure()` to be called again.

### Method 1: `_db_configure` fixture (recommended)

Override the `_db_configure` fixture in your test directory's `conftest.py`.
Adapter setup and cleanup run per test, ensuring test isolation.

```python
# tests/conftest.py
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
    # teardown: adapter-specific cleanup
    for (table,) in sqlite_conn.execute(
        "SELECT name FROM sqlite_master WHERE type='table'"
    ).fetchall():
        sqlite_conn.execute(f"DROP TABLE IF EXISTS [{table}]")
    reset()
```

The plugin provides a no-op default implementation of `_db_configure`, which `_db_seed_handler` fixture depends on.
When overridden in conftest.py, pytest's dependency resolution guarantees the following order:

1. `_db_configure` (overridden in conftest.py) -> reset + configure
2. `_db_seed_handler` (plugin) -> db_seed marker processing
3. Test execution
4. `_db_configure` teardown -> cleanup + reset

### Method 2: Session-scoped fixture

When per-test cleanup is not needed, you can configure once with a session-scoped fixture.

```python
@pytest.fixture(scope="session", autouse=True)
def _db_tavern(firestore_client):
    configure(
        adapter=FirestoreAdapter(firestore_client),
        base_path=Path(__file__).parent / "db",
    )
```

### Multiple DBs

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
    # Cleanup for each DB
    reset()
```

### configure() Parameters

| Parameter | Type | Required | Description |
|---|---|---|---|
| `adapter` | `DatabaseAdapter` | Either `adapter` or `adapters` | Single adapter |
| `adapters` | `dict[str, DatabaseAdapter]` | Either `adapter` or `adapters` | Named multiple adapters |
| `base_path` | `str \| Path \| None` | No | Base directory for data YAML files. Defaults to the current directory |

- Specifying both `adapter` and `adapters` raises an error
- Omitting both `adapter` and `adapters` raises an error
- `configure()` can only be called once. Subsequent calls raise an error (use `reset()` to clear)

---

## DB Seeding (db_seed marker)

### Basic

Add the `db_seed` marker to `marks` in the Tavern YAML. `set_db_data` is called before test execution.

```yaml
marks:
  - db_seed:
      - files:
          - seed/users.yaml
```

### Multiple DBs

Specify the adapter name with the `adapter` key.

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

### Omitting adapter

When only one adapter is registered, omit `adapter`. Specifying it raises an error.
Omitting `adapter` when multiple adapters are registered raises an error.

### files Limitation

Currently only 1 file per entry is supported.

```yaml
# OK
- files:
    - seed/users.yaml

# NG (multiple files not yet supported)
- files:
    - seed/users.yaml
    - seed/posts.yaml
```

This limitation will be lifted when the core's `set_db_data` supports multiple files.

### Specifying Variables

Pass values to `$var()` DSL via `variables` as a dict or JSON string.

```yaml
marks:
  - db_seed:
      - files:
          - seed/users.yaml
        variables:
          uid: "test-user-123"
          username: "Alice"
```

### Execution Timing

Executed once as a pytest fixture before the test function.
Operates per test, not per Tavern stage.

---

## DB State Verification (verify_db)

Called as an external function via Tavern's `verify_response_with`.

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
```

### Specifying adapter

For multiple DBs, specify the name with `adapter`.

```yaml
verify_response_with:
  - function: db_test_helpers.tavern:verify_db
    extra_kwargs:
      adapter: firestore
      files:
        - expected/users_after_create.yaml
  - function: db_test_helpers.tavern:verify_db
    extra_kwargs:
      adapter: postgres
      files:
        - expected/products_after_create.yaml
```

For a single DB, `adapter` can be omitted.

### Specifying variables

Pass variables to data YAML using `$var()` DSL. Specified as a dict or JSON string.

```yaml
verify_response_with:
  function: db_test_helpers.tavern:verify_db
  extra_kwargs:
    files:
      - expected/users.yaml
    variables:
      uid: "test-user-123"
```

---

## Mid-stage DB Operations (setup_db)

Use `setup_db` via `verify_response_with` to re-seed the DB mid-test.

```yaml
stages:
  - name: Call API to prepare initial data
    request:
      url: "{host}/init"
      method: POST
    response:
      status_code: 200
      verify_response_with:
        function: db_test_helpers.tavern:setup_db
        extra_kwargs:
          files:
            - seed/additional_data.yaml

  - name: Test with additional data present
    request:
      url: "{host}/users"
      method: GET
    response:
      status_code: 200
      verify_response_with:
        function: db_test_helpers.tavern:verify_db
        extra_kwargs:
          files:
            - expected/users_with_additional.yaml
```

`setup_db` has the same interface as `verify_db` (adapter, files, variables).
Internally calls `set_db_data`.

---

## Variable Support (Integration with $var)

Data YAML can use the `$var()` DSL. There are two ways to specify variables:

### 1. variables in extra_kwargs (verify_db / setup_db)

```yaml
verify_response_with:
  function: db_test_helpers.tavern:verify_db
  extra_kwargs:
    files:
      - expected/users.yaml
    variables:
      uid: "test-user-123"
```

### 2. variables in db_seed marker

```yaml
marks:
  - db_seed:
      - files:
          - seed/users.yaml
        variables:
          uid: "test-user-123"
```

`variables` should be passed as a dict (recommended) or a JSON object string.
If the value after `json.loads` is not a `dict`, a `ValueError` is raised.

---

## Path Resolution Rules

- Only relative paths can be specified in `files`. Absolute paths raise an error
- Relative paths are resolved against `configure(base_path=...)`
- If `base_path` is not specified, the current directory is used
- If the resolved path points outside `base_path`, an error is raised (directory traversal prevention)

```python
# When base_path=/app/tests/db
files: [seed/users.yaml]         # -> /app/tests/db/seed/users.yaml (OK)
files: [../../../etc/passwd]     # -> Error (outside base_path)
files: [/absolute/path.yaml]    # -> Error (absolute paths not allowed)
```

---

## API Reference

### configure

```python
def configure(
    *,
    adapter: DatabaseAdapter | None = None,
    adapters: dict[str, DatabaseAdapter] | None = None,
    base_path: str | Path | None = None,
) -> None
```

Register named adapters. Call once before test execution.

- `adapter`: Single adapter. Mutually exclusive with `adapters`
- `adapters`: Named multiple adapters. Mutually exclusive with `adapter`
- `base_path`: Base directory for data YAML files

### reset

```python
def reset() -> None
```

Clear the registration state from `configure()`. Allows `configure()` to be called again.
Used in `_db_configure` fixture teardown.

### verify_db

```python
def verify_db(
    response: Any,
    *,
    files: list[str],
    adapter: str | None = None,
    variables: dict[str, object] | str | None = None,
) -> None
```

External function for Tavern's `verify_response_with`. Verifies the DB state.

- `response`: `requests.Response` automatically passed by Tavern. Not used
- `files`: Paths to expected data YAML (currently 1 file only)
- `adapter`: Adapter name. Can be omitted if only one is registered
- `variables`: Variables for `$var()` DSL. dict (recommended) or JSON object string

Internally calls `verify_db_data(adapter, resolved_path, Config(variables=parsed_variables))`.

### setup_db

```python
def setup_db(
    response: Any,
    *,
    files: list[str],
    adapter: str | None = None,
    variables: dict[str, object] | str | None = None,
) -> None
```

External function for Tavern's `verify_response_with`. Seeds the DB.

- `response`: `requests.Response` automatically passed by Tavern. Not used
- `files`: Paths to seed data YAML (currently 1 file only)
- `adapter`: Adapter name. Can be omitted if only one is registered
- `variables`: Variables for `$var()` DSL. dict (recommended) or JSON object string

Internally calls `set_db_data(adapter, resolved_path, Config(variables=parsed_variables))`.

### db_seed Marker

```yaml
marks:
  - db_seed:
      - adapter: <string>     # Optional (for single DB)
        files:
          - <string>          # Path to data YAML (1 file only)
        variables:            # Optional. dict or JSON string
          key: value
```

A pytest custom marker. Calls `set_db_data` before test execution.
Automatically processed by the package's pytest plugin.

---

## pytest Plugin Internals

Registered as a pytest plugin via `entry_points` on package installation.

```toml
[project.entry-points.pytest11]
db_test_helpers.tavern = "db_test_helpers.tavern.plugin"
```

The plugin provides:

1. Registration of the `db_seed` marker (suppresses pytest's unknown marker warning)
2. `_db_configure` no-op fixture (can be overridden in conftest.py)
3. autouse fixture `_db_seed_handler` for automatic `db_seed` marker processing (depends on `_db_configure`)

Tavern converts `marks: - db_seed: <value>` to `@pytest.mark.db_seed(<value>)`.
This means the YAML list value is placed in `marker.args[0]`.

```python
# Internal implementation sketch (not user-facing code)
def pytest_configure(config):
    config.addinivalue_line("markers", "db_seed: Seed database before test")

@pytest.fixture
def _db_configure():
    """Override in conftest.py to configure the adapter before db_seed."""
    pass

@pytest.fixture(autouse=True)
def _db_seed_handler(request, _db_configure):
    marker = request.node.get_closest_marker("db_seed")
    if marker is None:
        return
    # Tavern: marks: - db_seed: [...]  ->  @pytest.mark.db_seed([...])
    # marker.args[0] is the list
    for item in marker.args[0]:
        adapter_name = item.get("adapter")
        files = item["files"]
        variables_str = item.get("variables")
        if len(files) != 1:
            raise ValueError("Currently only exactly 1 file per adapter is supported")
        adapter = _resolve_adapter(adapter_name)
        config = _build_config(variables_str)
        set_db_data(adapter, _resolve_path(files[0]), config)
```

---

## Error Cases

| Situation | Error |
|---|---|
| Both `adapter` and `adapters` specified in `configure()` | `ValueError` |
| Both `adapter` and `adapters` omitted in `configure()` | `ValueError` |
| Calling `configure()` twice (without `reset()`) | `RuntimeError` |
| Using `verify_db` / `setup_db` / `db_seed` without calling `configure()` | `RuntimeError` |
| Omitting `adapter` with multiple adapters registered | `ValueError` |
| Specifying a non-existent adapter name | `ValueError` |
| Absolute path in `files` | `ValueError` |
| More than 1 file in `files` | `ValueError` |
| Path pointing outside `base_path` | `ValueError` |
| Invalid JSON or non-`dict` `variables` | `ValueError` |
