from mongo_konten import config


def test_test_mode_uses_temp_db(monkeypatch):
    monkeypatch.setenv("MONGO_KONTEN_TEST", "1")
    monkeypatch.delenv("MONGO_KONTEN_DB", raising=False)
    s = config.load()
    assert s.test_mode
    assert s.db_path != config.DEFAULT_DB


def test_default_db(monkeypatch):
    monkeypatch.delenv("MONGO_KONTEN_TEST", raising=False)
    monkeypatch.delenv("MONGO_KONTEN_DB", raising=False)
    assert config.load().db_path == config.DEFAULT_DB
