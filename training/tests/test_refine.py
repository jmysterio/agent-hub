import copy

import pytest
from conftest import errors, make_segment

from training_video.refine import compare


def pair(video, before, after):
    technical, refined = copy.deepcopy(video), copy.deepcopy(video)
    technical["scenes"][0]["segments"] = [make_segment("s1", before)]
    refined["scenes"][0]["segments"] = [make_segment("s1", after)]
    return compare(technical, refined)


@pytest.mark.parametrize("before,after,word", [
    ("NEON//OPS reads GitHub.", "The dashboard reads GitHub.", "NEON//OPS"),
    ("It syncs every 5 minutes.", "It syncs every 10 minutes.", "10"),
    ("It syncs every 5 minutes.", "It syncs all the time, in minutes.", "5"),
    ("It never writes to GitHub.", "It writes to GitHub.", "never"),
    ("It writes to GitHub.", "It doesn't write to GitHub.", "not"),
    ("Six states exist.", "Six states exist, says Gartner.", "Gartner"),
    ("Jesse builds and Hyma checks.", "Jesse builds and checks.", "Hyma"),
    ("There are three kinds.", "There are four kinds.", "number 4"),
    ("It syncs every thirty minutes.", "It syncs every forty minutes.", "number 40"),
    ("It keeps five hundred rows.", "It keeps five thousand rows.", "number 1000"),
    ("It writes nothing.", "It writes everything.", "nothing"),
    ("It waits unless you merge.", "It waits when you merge.", "unless"),
])
def test_meaning_changes_are_errors(video, before, after, word):
    found = pair(video, before, after)
    assert errors(found) == ["scenes/intro"] * len(found) and found
    assert any(word in f.message for f in found)


@pytest.mark.parametrize("before,after", [
    ("Jesse builds the story.", "The story gets built by Jesse."),
    ("There are six states.", "There are 6 states."),
    ("It does not write.", "It doesn't write."),
    ("It cannot write.", "It can't write."),
    ("It reads GitHub. Then it stops.", "It reads GitHub, then stops."),
    ("Agent Hub's rules apply.", "The rules of Agent Hub apply."),
])
def test_plain_rewording_passes(video, before, after):
    assert pair(video, before, after) == []


def test_sentences_may_be_merged_or_split(video):
    refined = copy.deepcopy(video)
    refined["scenes"][0]["segments"] = [make_segment("s1", "Agent Hub holds one process, and every repo follows it.")]
    assert compare(video, refined) == []


def test_claim_ids_per_scene_must_match(video):
    refined = copy.deepcopy(video)
    refined["scenes"][0]["segments"][0]["claims"] = ["c2"]
    found = compare(video, refined)
    assert set(errors(found)) == {"scenes/intro"}
    assert "c2" in " ".join(f.message for f in found)


def test_missing_or_moved_scene_is_an_error(video):
    refined = copy.deepcopy(video)
    refined["scenes"].reverse()
    assert errors(compare(video, refined)) == ["scenes"]


def test_only_the_words_may_differ(video):
    refined = copy.deepcopy(video)
    refined["scenes"][1]["states"][0]["heading"] = "Reads and writes"
    refined["title"] = "Other"
    assert errors(compare(video, refined)) == ["title", "scenes/flow"]


def test_a_sentence_cannot_shed_its_evidence(video):
    refined = copy.deepcopy(video)
    refined["scenes"][0]["segments"][1].update(kind="transition", claims=[])
    assert errors(compare(video, refined)) == ["scenes/intro"]


def test_a_sentence_without_evidence_cannot_be_added(video):
    refined = copy.deepcopy(video)
    refined["scenes"][0]["segments"].append(dict(make_segment("s3", "It also runs on your phone.", []), kind="transition"))
    assert errors(compare(video, refined)) == ["scenes/intro"]
