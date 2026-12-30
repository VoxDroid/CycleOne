# How the estimates work

Everything here lives in `CycleOne/Services/CycleEngine.swift`, a set of pure functions with no storage and no state. The tests are in `CycleOneTests/CycleEngineTests.swift`. If you change a number in the code, change it here too and say where it comes from.

The app says "estimate" and "likely" on purpose. Nothing in it is birth control, a diagnosis or medical advice, and the wording in the app has to stay that way.

## From logged days to cycles

- Light, medium and heavy flow count as bleeding. Spotting doesn't.
- Bleeding days with at most two dry days between them are one period.
- A new bleed within 15 days of the last period's start never starts a new cycle. It's kept as bleeding between periods.
- From day 15 to day 20 it takes more than one light day to start a new cycle: either two days of bleeding, or a medium or heavy one.
- From day 21 on, any bleeding starts a new cycle.

The 15 and 21 day limits are choices made for this app, so that one odd day doesn't throw off the averages. 21 is where NICHD puts the lower end of a typical cycle [4].

## Averages

- The usual cycle is the mean of the last six cycles that aren't left out by hand.
- A cycle more than one and a half times the median is skipped, because it's more likely a period nobody logged. The Insights page says when that happened.
- Until there's a full cycle, the app uses the values from Settings: 28 days, a 5 day period and 14 days after ovulation. All three can be changed.

For comparison, a study of 612,613 cycles found a mean length of 29.3 days [1].

## The next period

Start of the last period plus the usual cycle length, with a range around it. The range is the standard deviation of the cycles used, rounded up, never less than a day (two days while there are fewer than four cycles) and never more than ten. With one cycle or none it's four days.

If the period is late, the following ones move back with it. After 90 days without a period the app stops guessing.

## Ovulation and the fertile window

Without other signs, ovulation is counted back 14 days from the next period. That's rough: in the same study the time after ovulation averaged 12.4 days, with 95% of cycles between 7 and 17 [1]. This is why the number can be changed in Settings and why the app shows a window.

Two things logged by the user beat the calendar:

- **A temperature rise.** Three readings in a row above the six before them, with the third at least 0.2 °C above the highest of those six. Ovulation is put on the day before the first high reading. The rise after ovulation is small, usually less than 0.3 °C, and has to hold for three days or more [7].
- **A positive ovulation test.** Ovulation is put on the next day. It usually follows within 24 to 36 hours [6].

When both are there, the temperature wins, because it shows that ovulation happened, while a test shows that it's coming.

The fertile window is the five days before ovulation and the day itself, which is the six-day window Wilcox and others found [2], plus one more day because the date is an estimate.

## Notes about seeing a doctor

`HealthNotes.swift` compares the log with published limits. It never names a cause.

| Note | When | Source |
|---|---|---|
| Short cycles | Two or more of the last six under 21 days | [4] |
| Long cycles | Two or more over 35 days | [4] |
| Cycles that vary | At least three, and more than 9 days between the shortest and longest | [3] |
| Long periods | Two or more over 7 days | [5] |
| No period | 90 days since the last one started | [4] |
| Bleeding between periods | In two or more of the last six cycles | [4] |
| Severe pain | 8 or more out of 10 on at least two days in 90 | [5] for the advice to get severe pain checked; the 8 is our choice |

Most of these have to happen twice before the app says anything, so that one forgotten entry doesn't worry anyone.

## Sources

1. Bull JR and others. Real-world menstrual cycle characteristics of more than 600,000 menstrual cycles. npj Digital Medicine, 2019. <https://pmc.ncbi.nlm.nih.gov/articles/PMC6710244>
2. Wilcox AJ, Dunson D, Baird DD. The timing of the "fertile window" in the menstrual cycle. BMJ, 2000. <https://pmc.ncbi.nlm.nih.gov/articles/PMC27529>
3. Munro MG and others. The two FIGO systems for normal and abnormal uterine bleeding symptoms. International Journal of Gynecology & Obstetrics, 2018. <https://doi.org/10.1002/ijgo.12666>
4. NICHD, National Institutes of Health. Menstrual irregularities. <https://www.nichd.nih.gov/health/topics/menstruation/conditioninfo/irregularities>
5. MedlinePlus, National Library of Medicine. <https://medlineplus.gov/ency/article/007496.htm>
6. MedlinePlus. Ovulation home test. <https://medlineplus.gov/ency/article/007062.htm>
7. Mayo Clinic. Basal body temperature. <https://www.mayoclinic.org/tests-procedures/basal-body-temperature/about/home/ovc-20393021>
