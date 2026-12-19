# AI-Based Analysis of Oil and Gas Fatal Incident Reports

**MATLAB and Simulink Challenge Project 260**: turning the IOGP 2025 fatal incident report from a PDF into evidence about how fatal incidents are caused and attributed.

![Attribution by cause and activity](results/08_attribution_by_cause_activity.png)

## The question

When an investigation says a worker was *"in the line of fire"*, is that a finding about the **person** or about the **plant** that let them stand there? The answer decides the fix: more training, or an engineering change.

IOGP reports already sort every causal factor into **PEOPLE (ACTS)** and **PROCESS (CONDITIONS)**, which makes this question measurable.

## Data

[IOGP Report 2025sf: Safety performance indicators – 2025 data – Fatal incident reports](https://www.iogp.org/bookstore/product/safety-performance-indicators-2025-data-fatal-incident-reports/) (June 2026), © International Association of Oil & Gas Producers. Free download from the IOGP bookstore. The PDF is **not included** in this repository: download it and place `2025sf.pdf` in the project folder.

## Workflow

1. **Load**: `extractFileText` reads the 46-page PDF.
2. **Extract**: a regular-expression parser splits the text at each `DATE:` field and pulls out date, country, deaths, cause, activity, Life-Saving Rule, narrative, what went wrong, corrective actions and every causal factor. Region and onshore/offshore headings are carried down as columns.
   - Handles section labels that run on from the previous line, page headers splitting records, a typo in one label (`SECONARY`), and records with no causal factors.
   - **Validated against IOGP's published totals: 40 incidents, 52 fatalities. ✔**
3. **Clean**: `tokenizedDocument`, stop words, lemmatisation and `bagOfWords`.
4. **Visualise**: word clouds, top words, fatalities by cause and activity, a cause × activity heatmap, a `geobubble` map, and onshore vs offshore by region.
5. **Classify by keyword**: rule-based cause classification, compared with IOGP's own CAUSE field using `confusionchart`.
6. **People vs Process**: count factor entries and label each incident People-dominant, Process-dominant, Mixed or Not allocated.
7. **Remedy vs diagnosis** (advanced track): corrective actions on the hierarchy of controls, compared by attribution with an effect size.
8. **Export**: incident and causal factor tables as CSV, plus all figures.

## Key findings (2025 data)

| | |
|---|---|
| Fatal incidents / fatalities | 40 / 52 |
| Deadliest cause | Caught in, under or between: 9 deaths |
| Deadliest activity | Maintenance, inspection, testing: 14 deaths |
| Onshore share of fatalities | 39 of 52 (75%) |
| Most cited Life-Saving Rule | Line of fire: 13 incidents |

**Keyword classification**
- Version 1 matched IOGP's cause in **30 / 40** narratives (75%).
- Most errors come from words with two meanings: *"in the line of **fire**"* (safety jargon), *"**ignition** key"* (a vehicle part) and *"**overboard** line"* (a pipe) triggered the fire and drowning rules.
- Version 2 removes those phrases first: **33 / 40** (82.5%).
- Some errors can't be fixed with keywords at all: two road-vehicle collisions are coded *Struck by* in one record and *Caught in* in another, so the labels themselves are inconsistent.
- The rules were tuned on these same 40 narratives, so this accuracy is optimistic.

**People vs Process**
- **79** PEOPLE (ACTS) entries vs **90** PROCESS (CONDITIONS) entries.
- Incidents: **17 Mixed**, **11 Process-dominant**, **9 People-dominant**, 3 with no factors allocated.
- The most frequent factor on each side mirrors the other, with **25 entries each**:
  - PEOPLE: *Improper position (in the line of fire)*
  - PROCESS: *Inadequate hazard identification or risk assessment*

The same event is recorded on both sides: the worker stood in the line of fire **because** the hazard was never identified. Most fatal incidents are not "human error" or "bad plant" but both, which argues for engineering and planning fixes alongside training.

![Top causal factors](results/09_top_causal_factors.png)

## Advanced track: does the remedy match the diagnosis?

The **corrective actions** field is free text with no coding. The script splits it into single statements (127 in 2025) and places each one on the **NIOSH hierarchy of controls**, from strongest to weakest: elimination, substitution, engineering, administrative, PPE. Then it tests whether incidents blamed mainly on **people** receive weaker remedies than incidents blamed on **process**.

![Remedies by attribution](results/10_remedy_hierarchy_by_attribution.png)

| Finding (2025 data) | |
|---|---|
| Administrative remedies (procedures, training, supervision) | **75%** of classified statements |
| Engineering controls | 24% |
| Elimination or substitution (the two strongest tiers) | **0** |
| Mean share of engineering-or-better controls: People-dominant incidents | **19%** (5 of 7 got none at all) |
| Same, Process-dominant / Mixed incidents | 27% / 30% |
| Effect size (rank-biserial, Process vs People) | r ≈ 0.2 (small), permutation p ≈ 0.66 |

**The industry's response is overwhelmingly administrative.** Not one 2025 fatality led to a recommendation to eliminate or substitute the hazard. Incidents blamed on workers received the fewest engineering fixes, which fits the concern that "human error" findings lead to training rather than design changes. But with only 7 and 11 incidents the difference is **not statistically significant**, so it is a hypothesis for multi-year data, not a conclusion.

![Hard controls per incident](results/11_hard_controls_per_incident.png)

Every statement and its assigned tier is saved in `results/corrective_actions_hierarchy.csv`, so the keyword coding can be audited by hand.

## How confident are these conclusions?

- One year and 40 incidents is a small sample. A single multi-fatality event moves the percentages a lot.
- Factor coding depends on each company's investigators. There is no standard for how many factors to list.
- 3 incidents have no causal factors and 3 are still under investigation.
- The People/Process thresholds (⅔ and ⅓) are a modelling choice.
- Stronger evidence would need several years of reports (2015–2025), a threshold sensitivity check, and independent re-coding by a second analyst.

## How to run

1. MATLAB R2021a or newer with **Text Analytics Toolbox** (Statistics and Machine Learning Toolbox is optional, for `confusionchart`).
2. Put `2025sf.pdf` in this folder.
3. Run `iogp_fatal_incident_analysis`.

The figures and CSV files are saved to `results/`. To produce the Live Script report: right-click the file, choose **Open as Live Script**, then **Export → PDF**.

## Next steps

- [ ] Parse earlier years (2015–2024) and track whether the People/Process balance has shifted
- [ ] Topic modelling (`fitlda`) and BERT embeddings to find near-duplicate incidents
- [ ] Supervised model (`fitcecoc`) to predict attribution from the narrative alone
- [x] Classify corrective actions onto the hierarchy of controls

## Author

Lakshmi Khanthn, Mechanical Engineering, Universiti Teknologi PETRONAS

## License

Code: MIT. Report data © IOGP, used with acknowledgement under IOGP's copyright notice.
