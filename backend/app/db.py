"""Small helper around PyMySQL. Every request opens one connection and one transaction."""
import os
import time
from contextlib import contextmanager
from datetime import datetime, timezone

import pymysql
from pymysql.cursors import DictCursor

from app import config


def connect(database=None):
    return pymysql.connect(
        host=config.DB_HOST,
        port=config.DB_PORT,
        user=config.DB_USER,
        password=config.DB_PASSWORD,
        database=database or config.DB_NAME,
        charset="utf8mb4",
        cursorclass=DictCursor,
        autocommit=False,
        # UTC everywhere, and READ COMMITTED to avoid extra locks between requests
        init_command="SET time_zone = '+00:00', SESSION transaction_isolation = 'READ-COMMITTED'",
    )


@contextmanager
def get_cursor():
    """Commits if the block finishes, rolls back if it raises."""
    conn = connect()
    try:
        with conn.cursor() as cur:
            yield cur
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def wait_for_db(seconds=60):
    # MySQL can take a while to start the first time
    deadline = time.time() + seconds
    while True:
        try:
            connect().close()
            return
        except pymysql.err.OperationalError:
            if time.time() > deadline:
                raise
            time.sleep(2)


def apply_schema(conn):
    path = os.path.join(os.path.dirname(os.path.dirname(__file__)), "db", "schema.sql")
    with open(path, encoding="utf-8") as f:
        sql = f.read()
    # drop comment lines, then run statement by statement
    lines = [line for line in sql.splitlines() if not line.strip().startswith("--")]
    with conn.cursor() as cur:
        for statement in "\n".join(lines).split(";"):
            if statement.strip():
                cur.execute(statement)
        # columns added after the first release; databases created earlier need them too
        for statement in UPGRADES:
            try:
                cur.execute(statement)
            except pymysql.err.OperationalError as e:
                if e.args[0] != 1060:  # 1060 = column already exists
                    raise
    conn.commit()


UPGRADES = [
    "ALTER TABLE Meals ADD COLUMN Description VARCHAR(500) AFTER Title",
]


def utc_now():
    return datetime.now(timezone.utc).replace(tzinfo=None)


def to_utc_naive(value):
    """MySQL DATETIME has no time zone, so we always store UTC without tzinfo."""
    if value.tzinfo is None:
        return value
    return value.astimezone(timezone.utc).replace(tzinfo=None)


def out(row):
    """Mark DB times as UTC so the app gets '...+00:00' and converts to local time."""
    if row is None:
        return None
    clean = {}
    for key, value in row.items():
        if isinstance(value, datetime):
            value = value.replace(tzinfo=timezone.utc)
        clean[key] = value
    return clean


def out_all(rows):
    return [out(r) for r in rows]
