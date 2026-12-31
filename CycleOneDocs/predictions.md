# How the estimates work

The rules are in `CycleOne/Services/CycleEngine.swift` and `OvulationRules.swift`, a set of pure functions with no storage and no state. The tests are `CycleEngineTests` and `OvulationTests`. If you change a number in the code, change it here too and say where it comes from.

The app says "estimate" and "likely" on purpose. Nothing in it is birth control, a diagnosis or medical advice, and the wording in the app has to stay that way.

## From logged days to cycles

- Light, medium and heavy flow count as bleeding. Spotting doesn't.
- Bleeding days with at most two dry days between them are one period.
- A new bleed within 15 days of the last period's start never starts a new cycle. It's kept as bleeding between periods.
- From day 15 to day 20, one or two light days aren't enough to start a new cycle. A medium or heavy day is, and so are three days of any flow.
- From day 21 on, any bleeding starts a new cycle.
- One or two days of bleeding with a fuller period less than 15 days later belong to the cycle before that period.

The 15 and 21 day limits are choices made for this app, so that one odd day doesn't throw off the averages. 21 is where NICHD puts the lower end of a typical cycle [4].

Spotting counts as bleeding between periods only when it's more than two days after a period and more than three days before the next one.

## Averages

- The usual cycle is the mean of the last six cycles that aren't left out by hand.
- The usual period is the median of those six, so one long bleed doesn't change it.
- A cycle that's 1.75 times the median of the others is skipped, because it's more likely a period nobody logged. The Insights page says when that happened, and the page of that cycle offers to add the period or to say that it really was that long. If more than a third of the cycles are that long, none is skipped: long cycles are then simply part of the pattern.
- Cycles that overlap a pregnancy, the time after a birth or a time without periods don't count. A pause that ends within ten days of a period starting leaves that cycle alone, because people often say a few days late that their period is back.
- Until there's a full cycle, the app uses the values from Settings: 28 days, a 5 day period and 14 days after ovulation. All three can be changed.

For comparison, a study of 612,613 cycles found a mean length of 29.3 days [1].

## The next period

Start of the last period plus the usual cycle length, with a range around it. The range is the standard deviation of the cycles used, rounded up. It's never more than ten days, and never less than the number of cycles can support: four days with fewer than three cycles, three with three to five, two with six. Those floors are our choice. Periods further ahead get a wider range, because each cycle in between adds its own uncertainty.

When a temperature rise or a test shows ovulation, the period is counted forward from there, since the time after ovulation varies less than the time before it.

A period only counts as late when its whole range has passed. The following ones then move back with it. After 90 days without a period, or the usual length plus 45 if that's more, the app stops guessing.

## Ovulation and the fertile window

Without other signs, ovulation is counted back 14 days from the next period, but never placed before day 8. That's rough: in the same study the time after ovulation averaged 12.4 days, with 95% of cycles between 7 and 17 [1]. The study doesn't count the day of ovulation itself, so on our scale its average is about 13. This is why the number can be changed in Settings and why the app shows a window.

Two things logged by the user beat the calendar:

- **A temperature rise.** Three readings in a row above the six before them, with the third at least 0.2 °C above the highest of those six. Ovulation is put on the day before the first high reading. The rise after ovulation is small, usually less than 0.3 °C, and has to hold for three days or more [7]. Readings of 37.5 °C and up are taken for a fever, and any reading can be marked to be ignored. A rise that falls back within eight days doesn't count, and neither do readings with long holes between them.
- **A positive ovulation test.** Ovulation is put on the day after the first positive of the latest run. It usually follows within 24 to 36 hours [6]. Tests before day 7 or after the likely range of the next period are left out.

When both are there, the temperature wins, because it shows that ovulation happened, while a test shows that it's coming. If the test turned positive more than two days after the rise, the rise was something else and the test wins.

The fertile window is the five days before ovulation and the day itself, which is the six-day window Wilcox and others found [2], plus one more day because the date is an estimate. With only the calendar to go on it's up to five days wider on both sides, depending on how much the cycles vary.

## Situations

The person says what the app is for right now. The app never guesses it from the log.

| Situation | What changes |
|---|---|
| Tracking | Nothing |
| Trying to conceive | Tests, temperature and cervical fluid are switched on in the log, and Today shows the likely best days |
| Pregnant | No estimates. The weeks are counted from the first day of the last period, 40 weeks or 280 days in all [8] |
| After a birth | No estimates until the person switches back. The app says that ovulation can return before the first period [9] |
| Perimenopause | The range is at least seven days, because cycles in a row often differ by that much [10]. Notes about cycle length are off |
| No periods | No estimates |

## Birth control

The app counts days and nothing else. The person sets the start and the pattern, and the first choices match the usual 21 days of use and 7 of break [11]. It says nothing about missed pills or whether a method still works, and sends people to a pharmacist or doctor for that.

An injection stays due until it's ticked off. A patch or ring that wasn't changed stays on the list for three days. The pill and the injection are ticked off in the same place, so a tick that comes much too early for an injection (more than four weeks before it was due) isn't taken for one.

With a hormonal method the fertile window and the ovulation estimate are hidden, because hormones usually stop or shift ovulation and a date from the calendar would mean nothing. The notes about missing, short and long cycles are off too.

## Patterns

- A symptom has "usual days" once it's in two cycles and on three days, and the middle half of its days covers no more than half the cycle.
- Today mentions a symptom when it was logged within a day of this point in at least half of the last six cycles, and in two or more. It takes three finished cycles. In the last ten days before a period the days are counted back from the period, because that end of the cycle varies less.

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
| Severe pain | 8 or more out of 10 on at least two days in 90 | [12] for the advice to get severe pain checked; the 8 is our choice |

Most of these have to happen twice before the app says anything, so that one forgotten entry doesn't worry anyone.

## Sources

1. Bull JR and others. Real-world menstrual cycle characteristics of more than 600,000 menstrual cycles. npj Digital Medicine, 2019. <https://pmc.ncbi.nlm.nih.gov/articles/PMC6710244>
2. Wilcox AJ, Dunson D, Baird DD. The timing of the "fertile window" in the menstrual cycle. BMJ, 2000. <https://pmc.ncbi.nlm.nih.gov/articles/PMC27529>
3. Munro MG and others. The two FIGO systems for normal and abnormal uterine bleeding symptoms. International Journal of Gynecology & Obstetrics, 2018. <https://doi.org/10.1002/ijgo.12666>
4. NICHD, National Institutes of Health. Menstrual irregularities. <https://www.nichd.nih.gov/health/topics/menstruation/conditioninfo/irregularities>
5. MedlinePlus, National Library of Medicine. <https://medlineplus.gov/ency/article/007496.htm>
6. MedlinePlus. Ovulation home test. <https://medlineplus.gov/ency/article/007062.htm>
7. Mayo Clinic. Basal body temperature. <https://www.mayoclinic.org/tests-procedures/basal-body-temperature/about/home/ovc-20393021>
8. Johns Hopkins Medicine. Calculating a due date. <https://www.hopkinsmedicine.org/health/wellness-and-prevention/calculating-a-due-date>
9. Healthdirect Australia. Periods while breastfeeding. <https://www.healthdirect.gov.au/periods-while-breastfeeding>
10. Harlow SD, Paramsothy P. Menstruation and the menopause transition. Obstetrics and Gynecology Clinics of North America, 2011. <https://pmc.ncbi.nlm.nih.gov/articles/PMC3232023>
11. East Sussex Healthcare NHS Trust. Using the combined contraceptive pill, patch or ring. <https://www.esht.nhs.uk/leaflet/using-the-combined-contraceptive-pill-patch-or-ring-also-known-as-combined-hormonal-contraception-chc/>
12. MedlinePlus. Painful menstrual periods. <https://medlineplus.gov/ency/article/003150.htm>
