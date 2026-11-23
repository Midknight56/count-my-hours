# Sources read by the lane on 22 Nov 2026 (copy the quotes word for word; do not change them)

## Weekly overtime preset (shared/rules/us-federal.json)

1. U.S. Department of Labor, elaws, Fair Labor Standards Act Advisor, "When is overtime pay due?",
   https://webapps.dol.gov/elaws/faq/esa/flsa/011.htm (HTTP 200, read 22 Nov 2026). Quote:
   "For covered, nonexempt employees, the Fair Labor Standards Act (FLSA) requires overtime pay at a rate of not less than one and one-half times an employee's regular rate of pay after 40 hours of work in a workweek."
2. Code of Federal Regulations, 29 CFR 778.101, eCFR,
   https://www.ecfr.gov/current/title-29/subtitle-B/chapter-V/subchapter-B/part-778/subpart-B/section-778.101
   (read through the eCFR renderer API, HTTP 200, 22 Nov 2026). Quote:
   "As a general standard, section 7(a) of the Act provides 40 hours as the maximum number that an employee subject to its provisions may work for an employer in any workweek without receiving additional compensation at not less than the statutory rate for overtime."

The page https://www.dol.gov/agencies/whd/overtime answered HTTP 403 to a script on 22 Nov 2026, so it is not quoted.

## Rule table check (22 Nov 2026, second read)

| Table | Rows | Source | HTTP | Figure |
| --- | --- | --- | --- | --- |
| shared/rules/us-federal.json | 1 (weekly) | elaws "When is overtime pay due?" and 29 CFR 778.101 (both above) | 200 and 200 | "one and one-half times" "after 40 hours of work in a workweek" |
| shared/rules/rounding.json | 4 (0, 5, 6, 15 minutes) | 29 CFR 785.48(b), https://www.ecfr.gov/current/title-29/subtitle-B/chapter-V/subchapter-B/part-785/subpart-C/subject-group-ECFR5d06fd2b1d4d5ae/section-785.48 | 200 | "to the nearest 5 minutes, or to the nearest one-tenth or quarter of an hour" |

Rounding quote (word for word): "It has been found that in some industries, particularly where time clocks are used, there has been the practice for many years of recording the employees' starting time and stopping time to the nearest 5 minutes, or to the nearest one-tenth or quarter of an hour."
Limit (word for word): "For enforcement purposes this practice of computing working time will be accepted, provided that it is used in such a manner that it will not result, over a period of time, in failure to compensate the employees properly for all the time they have actually worked."

MARKED for the lead (not fixed):
- Daily overtime: SPEC-G-PAY-CHECK.md section 5 (the "Overtime, daily" row) and S02 ("My place differs ... weekly or daily") name no state. So no state table exists and none was read. Daily overtime is the person's own custom rule only (spec: "The custom rule needs no pack"). A state pack needs the state named first, then its own primary read.
- The elaws page itself says: "Some states also have enacted overtime laws. Where an employee is subject to both the state and Federal overtime laws, the employee is entitled to overtime according to the higher standard". The S02 preset's source line should keep "My place differs" in view.
- No province rows: the spec names no Canadian province.
