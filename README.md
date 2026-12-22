# Candidate Filter Agent

Shortlists candidates from the weekly Availability Tracker (AT) against a Job Description (JD),
scores them on a fixed formula, and exports the shortlist plus a skill matrix to Excel.
Runs locally on your machine; the only external calls go to your Azure OpenAI deployments.

---

## 1. Setup (one time)

**Needs:** Python 3.10+, and in Azure AI Foundry:
- a **chat model deployment** (e.g. `gpt-4o`, `gpt-4.1`)
- an **embedding model deployment** (e.g. `text-embedding-3-small`) — recommended; optional

**Windows:**
1. Install Python 3.10+ from [python.org](https://www.python.org/downloads/) (tick *Add python.exe to PATH*).
2. Copy this folder to the machine. Skip `.venv` (it only works on the machine that made it; `run.bat`
   rebuilds it if you copy it anyway). Bring `.env` to keep your Azure settings, and `data\` to keep the last
   uploaded tracker.
3. Double-click `run.bat` (or run it in the VS Code terminal). The first run creates a virtual environment,
   installs packages, and, if there's no `.env`, creates one and opens it in Notepad. Fill in your Azure
   details, save, and run `run.bat` again. The browser opens at http://localhost:8000.

If port 8000 is already in use, `run.bat` offers to stop the process holding it. To use another port:
`set PORT=8080` then `run.bat`.

**Manual / macOS / Linux:**
```bash
python -m venv .venv
.venv\Scripts\activate          # Windows   (macOS/Linux: source .venv/bin/activate)
pip install -r requirements.txt
copy .env.example .env          # macOS/Linux: cp .env.example .env  -> then edit it
python -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
```
Open **http://localhost:8000**.

**VS Code:** open the folder, select the `.venv` interpreter, press **F5** ("Candidate Filter Agent").

---

## 2. Using it

1. **Inputs**
   - **Availability tracker** — the saved tracker is shown with its upload date and counts.
     Upload a new `.xlsx` to replace it. A warning appears if it is more than 7 days old.
     Optionally type a **role** (e.g. Data Engineer). Available/Proposed and allocated rows are written as JSON under
     `CandidateRepo / Role / Skill / Designation /`. Missing folders are created as the file is parsed.
     Set `CANDIDATE_REPO_PATH` (default in `.env`: `data/CandidateRepo`) and/or SharePoint app credentials.
   - **Job description** — upload a PDF / `.docx`, or switch to *Paste text*.
   - Click **Extract criteria**.
2. **Review criteria** — the agent fills in role, experience range, designations, locations,
   must-have and good-to-have skills, and an availability horizon. The horizon is inferred from explicit
   JD wording such as “available in 5 months”; otherwise it defaults to 2 months. Edit it before running.
   Allocated candidates are included when their `Allocation End Date` falls on or before the horizon. Blank
   dates count as currently available only for Available/Proposed rows. If the tracker has no `Allocation End Date` column, the UI warns that this filter
   cannot be checked. Changing the experience range re-derives designations. Click **Run evaluation**.
3. **Results** — funnel counts, the shortlist (Name, Email, Designation, L4, Score), the skill matrix,
   the **Near misses** tab, and **Download Excel** (sheet 1: Shortlisted Candidates, sheet 2: Skill Matrix with the
   criteria on top, sheet 3: Near Misses).
   *"Which tracker skills counted for each JD skill"* shows exactly which tracker terms were accepted.
   Click **Select candidates**, tick people, then **Score from resumes**. The app reads the PowerPoint linked
   in each selected candidate’s `Resume` tracker cell, downloads it in memory, and scores the skills found there against the JD skills,
   and sorts candidates by that score. The **Resume scores** tab shows per-skill credits; candidates with
   missing or unreadable resume links appear at the bottom. Download Excel includes these results as a fourth sheet.
   To contact selected candidates, keep selection mode open, enter an email subject and body, and click
   **Send to selected**. The app sends one email per candidate. The optional CC section requires both a person's
   name and email; the name determines the archive folder under `CandidateRepo/emails/<CC name>/`.
   Email templates accept `{{name}}`, `{{email}}`, `{{designation}}`, `{{l4}}`, `{{score}}`, and `{{role_title}}`.

### Email setup

Configure an organization-approved SMTP relay in `.env`: `SMTP_HOST`, `SMTP_PORT`, `SMTP_FROM`, and, if required,
`SMTP_USERNAME` / `SMTP_PASSWORD`. Use `SMTP_STARTTLS=true` for STARTTLS on port 587 or `SMTP_USE_SSL=true` for
implicit TLS. The outreach archive is written inside `CANDIDATE_REPO_PATH`, which should point to a local
OneDrive-synced SharePoint folder. This feature does not require Microsoft Graph.

---

## 3. How it works

```
Tracker upload (weekly)                         JD run (any number of times)
───────────────────────                         ─────────────────────────────
read 9 needed columns (fast reader)             JD text  (PDF / DOCX / pasted)
keep Available/Proposed + allocated rows [code]   AI: extract criteria -> you review/edit
split skills, list distinct terms    [code]     location filter                   [code]
embed each distinct term once        [AI]       designation filter                [code]
save to ./data (replaces last week)             skill matching:
                                                  exact matches                   [code]
                                                  AI lists related tools          [AI]
                                                  embedding shortlist             [code]
                                                  AI: direct / related / none     [AI]
                                                missing a must-have -> dropped    [code]
                                                  (missing exactly one -> near miss)
                                                score + sort                      [code]
```
The model decides only three things: reading the JD, listing related tools for each JD skill, and classifying
tracker skill terms against each JD skill. Matching happens at the level of distinct skill terms, not
candidates, so a JD run costs a few chat calls regardless of headcount. **Nothing the model decides is cached**:
every run asks it fresh, so a change to the prompts or the model takes effect immediately.

### Near misses
Candidates dropped because they are missing **one** must-have skill (`NEAR_MISS_MAX_MISSING`, default 1) while
matching at least one other must-have. They are scored with the same formula (0 for the missing skill) and listed
with the skill they are missing. With a single must-have there are no near misses, since missing it means
matching none.

### Direct and related matches
| Match | Meaning | Example for JD skill "Agentic AI" |
|---|---|---|
| **Direct** | Same skill, synonym, abbreviation, or a tool built for exactly that skill | Agentic AI, LangGraph, CrewAI, AutoGen |
| **Related** | Relevant platform/skill showing practical capability in the area | Azure AI Foundry, GCP Agentic / Vertex AI Agent Builder, LangChain, RAG |
| No match | Too generic, a competing product when the JD names a specific one, or only shares a word | Python, Machine Learning; Tableau for "Power BI"; JavaScript for "Java" |

Both direct and related matches satisfy a must-have. A related match earns `RELATED_MATCH_FACTOR` (default
**0.8**) × the normal credit, so direct matches rank higher; set it to `1.0` in `.env` to treat them equally.
To find related tools whose names look nothing like the JD skill (LangGraph vs "Agentic AI"), the model first
lists related tools per JD skill, and the tracker terms closest to each of those are also checked.
The results screen shows, per JD skill, the direct matches, the related matches and what was searched for.

### Rules (edit in `backend/config.py`)

| Designation | Experience band |
|---|---|
| Analyst | 0 to <3 yrs |
| Consultant | 3 to <6 |
| Senior Consultant | 6 to <9 |
| Manager | 9 to <12 |
| Associate Director | 12+ |

A designation is eligible when its band overlaps the JD range (4–8 → Consultant, Senior Consultant;
6–10 → Senior Consultant, Manager). "5+ years" is read as 5–8. Designations named in the JD override this.

| Skill found in | Credit |
|---|---|
| Primary skills (Expert) | 1.0 |
| Primary skills (Intermediate) | 0.75 |
| Primary skills (Beginner) | 0.5 |
| Primary skills (no level) / Primary Skillset | 0.75 |
| Secondary Skillset | 0.5 |
| Not found | 0 |

(× 0.8 when the match is *related* rather than *direct*)

**Score** = 70 × avg(must-have credit) + 30 × avg(good-to-have credit); must-haves count 100% when there are
no good-to-haves. A candidate is **dropped if any must-have scores 0** (`MUST_HAVE_RULE=any` in `.env` to drop
only when none match). Location aliases (Bangalore→Bengaluru, Gurgaon/Gurugram/Noida→Delhi, …) are in `LOCATION_ALIASES`.

### Files in `./data`
| File | Contents |
|---|---|
| `tracker_candidates.json` | Available/Proposed and allocated rows used by the availability filter |
| `tracker_meta.json` | file name, upload time, counts, locations |
| `term_embeddings.npy`, `term_index.json` | one vector per distinct skill term |

A new upload replaces all of these. No model decisions are stored.

---

## 4. Project layout
```
backend/
  main.py        API + serves the UI
  config.py      all business rules
  tracker.py     Excel reading + Status filter
  store.py       saved tracker + embeddings
  jd_parser.py   PDF / DOCX / text
  llm.py         Azure OpenAI chat + embeddings
  agent.py       JD extraction + skill-match prompts
  matcher.py     exact -> related tools -> embedding shortlist -> classify
  scoring.py     filters + score formula
  export.py          3-sheet Excel (4th sheet after resume scoring)
  sharepoint_sync.py CandidateRepo / Role / Skill / Level JSON
  resume_score.py    Resume PowerPoint extraction -> JD skill credits + sorted shortlist
  outreach.py        SMTP email delivery + CC-keyed outreach archive
frontend/        index.html, app.js, styles.css (no build step)
tests/           offline tests with a fake model
```

## 5. Tests (no Azure needed)
```bash
pip install -r requirements-dev.txt
python -m tests.make_test_data        # 10,000-row synthetic tracker + sample JDs in tests/data
pytest -q
```

## 6. Troubleshooting
| Message | Fix |
|---|---|
| *Azure OpenAI is not configured* | Fill `.env`, restart. |
| *…Resource not found / DeploymentNotFound* | `AZURE_OPENAI_DEPLOYMENT` must be the **deployment name**, not the model name; check the endpoint. |
| *…temperature…unsupported* | Handled automatically; or set `AZURE_OPENAI_TEMPERATURE=` (blank). |
| *The tracker is missing these columns* | Header names changed — update the `COL_*` names in `config.py`. |
| *Old .doc files aren't supported* | Save as .docx, or paste the text. |
| *No readable text in the JD file* | Scanned PDF — paste the text. |
| Embeddings warning after upload | Tracker is saved; embeddings are retried on the first run. Check the embedding deployment name. |
