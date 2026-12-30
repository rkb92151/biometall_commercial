# Orthopedic implant commercial analytics demo on Snowflake

**All data is synthetic.** Hospitals, surgeons, reps, buying groups and competitors are invented. No patient data.

## Before you start
- Start a Snowflake trial (30 days). AI features stay off on self-service trials until a credit card is added.
- Snowflake Intelligence is now called Snowflake CoWork. Legacy Snowsight dashboards were retired in 2026, so the dashboard here is a Streamlit app.

## The data
| Table | Rows | One row is |
|---|---|---|
| ACCOUNTS | 150 | a hospital, orthopedic specialty hospital or ASC |
| PRODUCTS | 20 | a product (11 implant systems, 6 consumables, 3 capital) |
| SURGEONS | 385 | a surgeon, linked to one account |
| REPS | 15 | a rep, who owns one territory |
| QUOTAS | 120 | a rep's quota for one quarter |
| SALES | 42518 | a product line on an order |
| OPPORTUNITIES | 420 | a robot, navigation or powered instrument deal |
| FISCAL_QUARTERS | 8 | a fiscal quarter |

The fiscal year runs October to September. FY26-Q4 ended September 30, 2026.

Known limits: won opportunities do not tie to capital orders in SALES, and nothing in the data proves *why* a surgeon stopped using our implants. One implant system counts as one procedure, a simplification of real component-level billing. Prices, costs and discounts are illustrative, not market benchmarks.

## The walkthrough
### 1. Load: `01_setup_and_load.sql`
Run to the PAUSE line, upload the 8 CSVs to the stage, then run the rest. Check the row counts.

### 2. Explore: `02_explore.sql`
Run Q1 to Q9 in order. The path is: is the data sound, what happened, where, why, what next.

### 3. Dashboard: `03_dashboard_app.py`
In a Workspace, create a Streamlit app, paste this in and run it. Start on Southeast, then switch to West: its quota looks healthy while its implant margin falls.

### 4. Semantic view and agent: `04_semantic_view_and_agent.sql`
- **4A** defines each metric once, with synonyms and fiscal calendar rules.
- **4B** checks the semantic view against your exploration SQL. Do not go on until they match.
- **4C** creates the agent. Find it under AI & ML > Agents.
- **4D** gives business users a read-only role.

### 5. Test the agent against known answers
Ask each question, open the SQL it generated, and compare.

| Question | Expected answer |
|---|---|
| What was net revenue in FY26 compared with FY25? | $139.6M vs $127.5M |
| Which region was furthest below quota in FY26? | Southeast, 79.1% |
| How did implant discount and margin change in the West from FY25-Q4 to FY26-Q4? | Discount 33.2% to 46.1%; margin 68.7% to 61.1% |
| Which surgeons did 20+ procedures with us in FY25 and none in FY26-Q4? | 10 surgeons at A006, A034, A079, A094 and A095, all Southeast |
| Which account with 700+ annual implant procedures has our lowest FY26 procedure share? | A105, Lakemont Orthopedic Hospital, 3.1% |
| What is our win rate against VantaOrtho? | 28.6% of 140 closed deals |
| What is quota attainment for Shoulders? | It should decline: quota is not set by product |
| Which implant had the most patient complications? | It should decline: not in the data |

Record pass or fail for each. Fix a failure in the semantic view first, then in the agent instructions.

## The story to tell
1. **Southeast is at 79% of quota because surgeons left, not hospitals.** Ten joint replacement surgeons at five hospitals stopped using our implants between October 2025 and February 2026. They were worth $7.3M in FY25. All five hospitals still order, so an account-level report would miss it. Action: surgeon-by-surgeon outreach to find out why.
2. **West makes its number by discounting.** It is at 99.7% of quota, but implant discount rose 13 points and implant margin fell about 8. Action: discount approval thresholds.
3. **Robotics pulls through implants.** Across 24 accounts, average quarterly implant procedures rose from 41 the quarter before the first robot or navigation system to 74 three quarters after. This is a before/after comparison, not proof of cause; volume was also growing generally.
4. **Eight high-volume accounts give us under 5% of their implant procedures.** Watch the trap in Q6: A079, A094 and A034 also rank low, but they are Southeast accounts that lost surgeons, not new white space.

## Clean up
`USE ROLE ACCOUNTADMIN; DROP DATABASE MEDDEVICE_DEMO; DROP WAREHOUSE DEMO_WH; DROP ROLE COMMERCIAL_VIEWER;`
