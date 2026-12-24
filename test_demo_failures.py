"""Deliberately failing tests to show failures in groundcover. Do not merge."""
import pytest

from app import app


def test_demo_wrong_status():
    response = app.test_client().get("/healthz")
    assert response.status_code == 503, "demo: expected an unhealthy app"


def test_demo_unhandled_exception():
    raise RuntimeError("demo: simulated crash inside a test")


@pytest.fixture
def broken_dependency():
    raise ConnectionError("demo: database unavailable during setup")


def test_demo_setup_error(broken_dependency):
    pass


@pytest.mark.skip(reason="demo: skipped test")
def test_demo_skipped():
    pass
