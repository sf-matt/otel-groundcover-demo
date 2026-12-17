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
