# Armenian Road Police question bank review

The source snapshot was retrieved on 20 November 2026 from the Armenian column of the [Road Police examination index](https://roadpolice.am/hy/viv-exam). The local manifest records each resolved PDF URL, SHA-256, file path, page count, title and question count checks, and any extraction issues.

This report records the staging snapshot. The [A/B/C internal review](abc-internal-review.md) documents the subsequent validation and Android test build.

| Category | Group | PDF downloaded | Pages | Expected | Extracted | Printed keys | Diagram crops | Verified questions | Images verified | Production approval |
| --- | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| A/B/C | 1 | Yes | 52 | 147 | 147 | 147 | 126 | 0 | Pending | Pending |
| A/B/C | 2 | Yes | 18 | 82 | 82 | 82 | 10 | 0 | Pending | Pending |
| A/B/C | 3 | Yes | 9 | 59 | 59 | 59 | 0 | 0 | No crops | Pending |
| A/B/C | 4 | Yes | 75 | 181 | 181 | 181 | 180 | 0 | Pending | Pending |
| A/B/C | 5 | Yes | 56 | 136 | 136 | 136 | 133 | 0 | Pending | Pending |
| A/B/C | 6 | Yes | 37 | 95 | 95 | 95 | 88 | 0 | Pending | Pending |
| A/B/C | 7 | Yes | 49 | 127 | 127 | 127 | 114 | 0 | Pending | Pending |
| A/B/C | 8 | Yes | 10 | 53 | 53 | 53 | 4 | 0 | Pending | Pending |
| A/B/C | 9 | Yes | 35 | 119 | 119 | 119 | 60 | 0 | Pending | Pending |
| A/B/C | 10 | Yes | 9 | 51 | 51 | 51 | 0 | 0 | No crops | Pending |
| D/T | 1 | Yes | 62 | 164 | 164 | 164 | 138 | 0 | Pending | Pending |
| D/T | 2 | Yes | 20 | 87 | 87 | 87 | 10 | 0 | Pending | Pending |
| D/T | 3 | Yes | 15 | 87 | 87 | 87 | 4 | 0 | Pending | Pending |
| D/T | 4 | Yes | 83 | 205 | 205 | 205 | 188 | 0 | Pending | Pending |
| D/T | 5 | Yes | 74 | 206 | 206 | 206 | 160 | 0 | Pending | Pending |
| D/T | 6 | Yes | 47 | 136 | 136 | 136 | 98 | 0 | Pending | Pending |
| D/T | 7 | Yes | 59 | 161 | 161 | 161 | 123 | 0 | Pending | Pending |
| D/T | 8 | Yes | 27 | 116 | 116 | 116 | 28 | 0 | Pending | Pending |
| D/T | 9 | Yes | 39 | 167 | 167 | 167 | 47 | 0 | Pending | Pending |
| D/T | 10 | Yes | 9 | 51 | 51 | 51 | 0 | 0 | No crops | Pending |
| **Total** | **20** | **20** | **785** | **2,430** | **2,430** | **2,430** | **1,511** | **0** | **0 full groups** | **0 groups cleared** |

An independent PDF text reader matched all 2,430 question prompts, ordered option lists, and printed keys after normalizing line breaks and whitespace. The structural checks found no duplicate IDs or missing crop files. A wrapped decimal that the first pass had treated as an option label was corrected before the comparison. A page-by-page vector scan found only page decoration outside the embedded diagrams, and sample crops were checked against source pages.

Every group has zero editorially approved questions, zero fully signed-off diagram sets, and zero production imports. The local SQLite review database contains all extracted questions and stable IDs. A review record includes option order, the printed answer index, its PDF page, the diagram path where applicable, and unresolved checks. Full question and diagram sign-off, statutory section assignments, and a source for the three psychological screening items remain pending.

The Road Police index publishes the files for public access. The redistribution status for the question compilation and diagrams remains unconfirmed. Article 4 of the Armenian copyright law excludes specified official documents, including legal acts, and the site and linked PDFs did not establish a reuse grant for these materials. The review data stays outside production APKs and the iOS bundle. [Armenian copyright law, Article 4](https://www.arlis.am/hy/acts/86179)

The shared exam configuration matches Government Decision 385-N. The candidate must pass all three psychological screening questions before answering the 20 knowledge questions. The knowledge questions use the statutory 2/15/2/1 split, the test limit is 30 minutes, and the passing threshold is 18 correct knowledge answers. Category applicability determines the eligible pool. [Decision 385-N, Annex 1 §§14–20](https://www.arlis.am/hy/acts/227433)

## Reproduce the review

```powershell
python -m pip install pdfplumber
python tool/review_official_bank.py build/question-review/official-2026-11-20 --version 2026-11-20
```

Use a new directory for each run. The output contains the source HTML, the PDFs under `official`, group review JSON and diagram crops under `groups`, `manifest.json`, and `review.sqlite`. Use `tool/stage_bank.py` to combine the group review exports when preparing an approved revision. The publishing command in the README checks permission and question verification before updating the bundled bank.
