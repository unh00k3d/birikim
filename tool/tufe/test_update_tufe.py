"""Tests for update_tufe.py: python -m unittest discover -s tool/tufe

testdata/evds_tufe_sample.json has the shape of an EVDS3 answer for
TP.GENENDEKS.T1 (items with "Tarih" as YYYY-M, the value as a string, null for
a month not published yet), filled with the bundled series up to Aug 2026.
"""

import json
import os
import tempfile
import unittest
from unittest import mock

import update_tufe as t

HERE = os.path.dirname(os.path.abspath(__file__))
SAMPLE = os.path.join(HERE, "testdata", "evds_tufe_sample.json")
BUNDLED = os.path.join(HERE, "..", "..", "assets", "data", "tufe.json")


def sample():
    with open(SAMPLE, encoding="utf-8") as f:
        return json.load(f)


class ParseTest(unittest.TestCase):
    def test_sample_gives_the_official_months(self):
        months = t.parse_evds(sample())
        self.assertEqual(len(months), 80)
        self.assertEqual(next(iter(months)), "2020-01")
        bundled = t.read_months(BUNDLED)  # grows each month; compare the overlap
        self.assertEqual(months, {k: v for k, v in bundled.items() if k <= "2026-08"})
        self.assertEqual(max(months), "2026-08")
        self.assertEqual(months["2022-10"], 1084.0)

    def test_unpublished_month_is_skipped(self):
        self.assertNotIn("2026-09", t.parse_evds(sample()))

    def test_date_formats(self):
        for tarih in ["2026-9", "2026-09", "09-2026", "01-09-2026", " 2026-9 "]:
            self.assertEqual(t.month_key(tarih), "2026-09", tarih)
        for bad in ["2026-13", "2026", "Eylül 2026", None]:
            with self.assertRaises(t.BadSeries, msg=bad):
                t.month_key(bad)

    def test_numbers_as_numbers_or_strings(self):
        payload = {
            "items": [
                {"Tarih": "2026-7", "TP_GENENDEKS_T1": 4211.58},
                {"Tarih": "2026-8", "TP_GENENDEKS_T1": "4289.2300"},
                {"Tarih": "2026-9", "TP_GENENDEKS_T1": ""},
            ]
        }
        self.assertEqual(t.parse_evds(payload), {"2026-07": 4211.58, "2026-08": 4289.23})

    def test_months_before_2020_are_dropped(self):
        payload = {
            "items": [
                {"Tarih": "2019-12", "TP_GENENDEKS_T1": "440.5"},
                {"Tarih": "2020-1", "TP_GENENDEKS_T1": "446.45"},
            ]
        }
        self.assertEqual(t.parse_evds(payload), {"2020-01": 446.45})

    def test_wrong_answers_fail(self):
        for payload in [
            {},
            {"items": []},
            {"error": "Invalid key"},
            "<html>",
            {"items": [{"Tarih": "2026-9", "TP_GENENDEKS_T1": None}]},
            {"items": [{"Tarih": "2026-9", "TP_GENENDEKS_T1": "0"}]},
            {"items": [{"Tarih": "2026-9", "TP_GENENDEKS_T1": "-3"}]},
            {"items": [{"Tarih": "2026-9", "TP_GENENDEKS_T1": "abc"}]},
            {"items": [{"Tarih": "2026-9", "OTHER": "4300"}]},
        ]:
            with self.assertRaises(t.BadSeries, msg=repr(payload)):
                t.parse_evds(payload)


class CheckTest(unittest.TestCase):
    def test_new_month_passes(self):
        current = {"2026-07": 4211.58}
        t.check_against(current, {"2026-07": 4211.58, "2026-08": 4289.23})

    def test_lost_month_fails(self):
        with self.assertRaises(t.BadSeries):
            t.check_against({"2026-07": 1.0, "2026-08": 2.0}, {"2026-08": 2.0})


class FetchCommandTest(unittest.TestCase):
    def run_fetch(self, current, payload):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "tufe.json")
            out = os.path.join(d, "output")
            with open(path, "w", encoding="utf-8") as f:
                f.write(t.dump(current))
            env = {"EVDS_API_KEY": "test", "GITHUB_OUTPUT": out}
            with mock.patch.dict(os.environ, env), mock.patch.object(
                t, "fetch_evds", return_value=payload
            ):
                t.cmd_fetch(path)
            with open(path, encoding="utf-8") as f, open(out, encoding="utf-8") as o:
                return f.read(), o.read()

    def test_adds_the_new_month(self):
        full = t.parse_evds(sample())
        older = {k: v for k, v in full.items() if k < "2026-08"}
        text, output = self.run_fetch(older, sample())
        self.assertEqual(text, t.dump(full))
        self.assertEqual(output, "changed=true\nlatest=2026-08\n")

    def test_same_series_changes_nothing(self):
        full = t.parse_evds(sample())
        text, output = self.run_fetch(full, sample())
        self.assertEqual(text, t.dump(full))
        self.assertEqual(output, "changed=false\nlatest=2026-08\n")

    def test_cut_off_answer_leaves_the_file(self):
        full = t.parse_evds(sample())
        short = {"items": sample()["items"][:10]}
        with self.assertRaises(t.BadSeries):
            self.run_fetch(full, short)


class OutputTest(unittest.TestCase):
    def test_dump_keeps_the_bundled_layout(self):
        with open(BUNDLED, encoding="utf-8") as f:
            text = f.read()
        self.assertEqual(t.dump(t.read_months(BUNDLED)), text)

    def test_firestore_body(self):
        body = t.firestore_body("demo", {"2026-07": 4211.58, "2026-08": 4289.23})
        (write,) = body["writes"]
        self.assertEqual(
            write["update"]["name"],
            "projects/demo/databases/(default)/documents/inflation/tufe",
        )
        self.assertEqual(
            write["update"]["fields"]["months"]["mapValue"]["fields"]["2026-08"],
            {"doubleValue": 4289.23},
        )
        self.assertEqual(
            write["updateTransforms"],
            [{"fieldPath": "updatedAt", "setToServerValue": "REQUEST_TIME"}],
        )

    def test_key_stays_out_of_the_url(self):
        url = t.evds_url()
        self.assertIn("series=TP.GENENDEKS.T1", url)
        self.assertIn("type=json", url)
        self.assertNotIn("key", url)


if __name__ == "__main__":
    unittest.main()
