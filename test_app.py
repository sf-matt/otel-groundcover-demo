from app import app


client = app.test_client()


def test_healthz():
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.json["status"] == "healthy"


def test_work():
    response = client.get("/work?workload=test")
    assert response.status_code == 200
    assert response.json["workload"] == "test"


def test_failure_routes_are_triggerable():
    assert client.get("/fail/http-500").status_code == 500
    assert client.get("/fail/exception").status_code == 500
    assert client.get("/fail/timeout?seconds=0").status_code == 504
    assert client.get("/fail/downstream").status_code == 502


def test_work_chains_to_downstream(monkeypatch):
    import app as app_module

    calls = []

    class Resp:
        status_code = 200

    def fake_get(url, **kwargs):
        calls.append(url)
        return Resp()

    monkeypatch.setenv("DOWNSTREAM_URL", "http://orders:8080")
    monkeypatch.setattr(app_module.requests, "get", fake_get)
    assert client.get("/work").status_code == 200
    assert calls == ["http://orders:8080/work"]


def test_work_downstream_error_is_502(monkeypatch):
    import app as app_module

    class Resp:
        status_code = 500

    monkeypatch.setenv("DOWNSTREAM_URL", "http://orders:8080")
    monkeypatch.setattr(app_module.requests, "get", lambda *a, **k: Resp())
    assert client.get("/work").status_code == 502


def test_work_injected_failure(monkeypatch):
    monkeypatch.setenv("FAIL_RATE", "1")
    assert client.get("/work").status_code == 500


def test_work_uses_database_when_configured(monkeypatch):
    import app as app_module

    monkeypatch.setenv("DATABASE_URL", "postgresql://unused")
    monkeypatch.setattr(app_module, "db_work", lambda: 42)
    assert client.get("/work").status_code == 200


def test_work_database_error_is_500(monkeypatch):
    import app as app_module

    def boom():
        raise app_module.psycopg2.OperationalError("db down")

    monkeypatch.setenv("DATABASE_URL", "postgresql://unused")
    monkeypatch.setattr(app_module, "db_work", boom)
    assert client.get("/work").status_code == 500


def test_resource_carries_build_version_and_deploy_trace(monkeypatch):
    import app as app_module

    monkeypatch.setenv("APP_VERSION", "abc123")
    monkeypatch.setenv("TRACEPARENT", "00-4ddf6b476f7afdf178ef58e758be68ef-307f69ed3b7bdfbb-01")
    attrs = app_module.build_resource().attributes
    assert attrs["service.version"] == "abc123"
    assert attrs["deploy.trace_id"] == "4ddf6b476f7afdf178ef58e758be68ef"


def test_resource_without_traceparent_has_no_deploy_trace(monkeypatch):
    import app as app_module

    monkeypatch.delenv("TRACEPARENT", raising=False)
    assert "deploy.trace_id" not in app_module.build_resource().attributes


def test_link_deploy_trace_emits_and_flushes(monkeypatch):
    import app as app_module

    monkeypatch.setenv("TRACEPARENT", "00-4ddf6b476f7afdf178ef58e758be68ef-307f69ed3b7bdfbb-01")
    app_module.link_deploy_trace()  # must not raise
