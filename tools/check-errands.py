"""Executable design checks for docs/errand-protocol.md. Standard library only.

Models serialized actions at commit boundaries. There is no network, editor,
persistence layer or clock here. Run with python3 tools/check-errands.py.
"""
from itertools import permutations
import json
from pathlib import Path


class Run:
    """One claimed participant, with an in-memory capability."""

    def __init__(self, packet):
        self.id = packet["run"]
        self.slots = {g["id"]: [s["id"] for s in g["slots"]] for g in packet["groups"]}
        self.versions = {g: [] for g in self.slots}
        self.receipts = {}
        self.state = "active"
        self.access = True

    @property
    def heads(self):
        return {g: len(values) for g, values in self.versions.items()}

    def close(self, reason):
        if self.state == "active":
            self.state = reason
        if reason in ("expired", "interrupted", "revoked"):
            self.access = False

    def send(self, request):
        if not self.access or request["run"] != self.id:
            return "unavailable"
        key = request["request_id"]
        body = json.dumps(request, sort_keys=True)
        if key in self.receipts:
            original, receipt = self.receipts[key]
            return receipt if original == body else "request_mismatch"
        if self.state != "active":
            return "unavailable"
        if key <= max(self.receipts, default=0):
            return "outcome_unknown"
        if request["method"] == "publish":
            group = request["group"]
            values = request["values"]
            if self.slots.get(group) != [v["id"] for v in values]:
                return "invalid_output"
            if request["expected"] != self.heads[group]:
                return "revision_conflict"
            self.versions[group].append(tuple(v["text"] for v in values))
            receipt = (self.id, key, group, self.heads[group])
        elif request["method"] == "finish":
            if request["heads"] != self.heads or not all(self.heads.values()):
                return "incomplete"
            self.state = "finished"
            receipt = (self.id, key, tuple(self.heads.items()))
        else:
            raise ValueError("unsupported model operation")
        self.receipts[key] = body, receipt
        return receipt


def check_publication(packet, cost, questions, finish):
    run = Run(packet)
    assert run.send(dict(cost, run="r_B")) == "unavailable"
    assert run.send(dict(cost, values=cost["values"][:1])) == "invalid_output"
    assert run.send(finish) == "incomplete"
    receipt = run.send(cost)
    assert run.send(dict(cost, expected=1)) == "request_mismatch"
    assert run.send(dict(cost, request_id=2)) == "revision_conflict"
    run.send(questions)
    assert run.send(dict(finish, heads={"cost": 1})) == "incomplete"
    done = run.send(finish)
    assert run.state == "finished" and run.send(finish) == done
    assert run.send(cost) == receipt
    run.close("expired")
    assert run.send(cost) == "unavailable" and run.state == "finished"

    # The same upload can arrive twice. Either delivery may reach the host first.
    count = 0
    endings = {"stop": "revoked", "deadline": "expired", "crash": "interrupted"}
    for order in permutations(["upload", "retry", "finish", *endings]):
        run = Run(packet)
        run.send(questions)
        upload = dict(cost, request_id=3)
        for action in order:
            if action in endings:
                run.close(endings[action])
            elif action == "finish":
                run.send(dict(finish, request_id=4))
            else:
                run.send(upload)
        # Independent oracle computed from positions rather than transitions.
        pos = order.index
        first_end = min(endings, key=pos)
        delivered = min(pos("upload"), pos("retry"))
        finished = delivered < pos("finish") < pos(first_end)
        assert run.state == ("finished" if finished else endings[first_end]), order
        assert run.heads["cost"] == int(delivered < pos(first_end)), order
        assert run.heads["questions"] == 1 and not run.access, order
        count += 1
    return count


def check_editor():
    # A fully loaded calculation is pinned at v2, with a live import preview.
    # Two deliveries of one UI action share an ID. Undo targets this import.
    count = 0
    for order in permutations(["publish", "type", "source", "target", "click", "retry", "undo"]):
        versions = ["v1", "v2"]
        pinned = versions[-1]
        draft = None
        source = 100
        target = "old"
        consumed = False
        commits = 0
        undos = 0
        for action in order:
            if action == "publish":
                versions.append("v3")
            elif action == "type":
                draft = pinned + " edited"
            elif action == "source":
                source = 200
            elif action == "target":
                target = "human"
            elif action in ("click", "retry") and not consumed:
                consumed = True
                if draft is None and source == 100 and target == "old":
                    target = pinned
                    commits += 1
            elif action == "undo" and target == pinned:
                target = "old"
                undos += 1
        pos = order.index
        decision = min(pos("click"), pos("retry"))
        accepted = decision < min(map(pos, ("type", "source", "target")))
        assert commits == int(accepted), order
        assert undos == int(accepted and decision < pos("undo") < pos("target")), order
        assert draft == "v2 edited" and target == "human", order
        assert versions == ["v1", "v2", "v3"], order
        count += 1
    return count


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions to run the design checks.")
    spec = Path(__file__).resolve().parents[1] / "docs" / "errand-protocol.md"
    example = spec.read_text(encoding="utf-8").split("```jsonl\n")[1].split("```")[0]
    messages = [json.loads(line) for line in example.splitlines()]
    print(check_publication(*messages), "publication orderings passed")
    print(check_editor(), "pinned draft and import orderings passed")
