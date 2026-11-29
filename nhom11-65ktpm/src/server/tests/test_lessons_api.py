from scripts.load_content import DATA_DIR, load_content, read_lesson_files


def test_list_lessons_returns_complete_snapshot_even_with_mixed_content_versions(
    client, db_session
):
    expected_count = len(read_lesson_files(DATA_DIR))
    lessons = load_content(db_session)
    db_session.commit()
    changed = lessons[0]
    changed.content_version = 3
    db_session.commit()

    response = client.get("/api/lessons?since_version=3")
    assert response.status_code == 200, response.text
    all_lessons = response.json()
    assert len(all_lessons) == expected_count
    assert {lesson["contentVersion"] for lesson in all_lessons} == {1, 3}

    first = all_lessons[0]
    assert first["serverId"] == lessons[0].id
    assert first["id"] == "hsk1-greetings-01"
    assert first["level"] == "HSK1"
    assert first["schemaVersion"] == 1
    assert first["vocabulary"][0]["id"] == "ni-hao"
    assert first["grammarPoints"]
    assert first["aiScenario"]["openingLine"]


def test_lesson_response_accepts_empty_vocabulary_and_extra_nested_data(client, db_session):
    lesson = load_content(db_session)[0]
    lesson.words.clear()
    lesson.grammar_points = [{"id": "g1", "pattern": "…", "newField": "ignored by old clients"}]
    lesson.ai_scenario = {
        "aiRole": "Bạn mới",
        "learnerRole": "Người học",
        "situation": "Gặp nhau.",
        "openingLine": "你好！",
        "newField": "future schema",
    }
    db_session.commit()

    response = client.get("/api/lessons")

    assert response.status_code == 200, response.text
    payload = next(item for item in response.json() if item["serverId"] == lesson.id)
    assert payload["vocabulary"] == []
    assert payload["grammarPoints"][0]["newField"] == "ignored by old clients"
    assert payload["aiScenario"]["newField"] == "future schema"


def test_get_lesson_by_server_id_and_404(client, db_session):
    lesson = load_content(db_session)[0]
    db_session.commit()

    response = client.get(f"/api/lessons/{lesson.id}")
    assert response.status_code == 200, response.text
    payload = response.json()
    assert payload["serverId"] == lesson.id
    assert payload["id"] == lesson.code

    missing = client.get("/api/lessons/99999")
    assert missing.status_code == 404
    assert missing.json()["detail"] == "Không tìm thấy bài học"
