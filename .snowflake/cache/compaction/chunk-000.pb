
ö'
03_dashboard_app.py÷&# STEP 3. Streamlit in Snowflake dashboard. ALL DATA IS SYNTHETIC.
import altair as alt
import pandas as pd
import streamlit as st

st.set_page_config(page_title="Implant commercial performance", layout="wide")
conn = st.connection("snowflake")
DB = "MEDDEVICE_DEMO.COMMERCIAL"
BLUE, GRAY = "#257de0", "#b5b4ae"


@st.cache_data(ttl=600)
def load():
    # Sales and quota are each summed to region + quarter BEFORE joining, so quota is not double counted
    trend = conn.query(f"""
        WITH S AS (SELECT r.REGION, s.FISCAL_QUARTER, SUM(s.NET_REVENUE) AS NET,
                          SUM(CASE WHEN p.PRODUCT_TYPE = 'Implant' THEN s.NET_REVENUE ELSE 0 END) AS IMPLANT_NET,
                          SUM(CASE WHEN p.PRODUCT_TYPE = 'Implant' THEN s.GROSS_REVENUE ELSE 0 END) AS IMPLANT_GROSS,
                          SUM(CASE WHEN p.PRODUCT_TYPE = 'Implant' THEN s.COGS ELSE 0 END) AS IMPLANT_COGS
                   FROM {DB}.SALES s JOIN {DB}.PRODUCTS p ON p.PRODUCT_ID = s.PRODUCT_ID JOIN {DB}.REPS r ON r.REP_ID = s.REP_ID GROUP BY r.REGION, s.FISCAL_QUARTER),
             T AS (SELECT r.REGION, q.FISCAL_QUARTER, SUM(q.QUOTA_AMOUNT) AS QUOTA
                   FROM {DB}.QUOTAS q JOIN {DB}.REPS r ON r.REP_ID = q.REP_ID GROUP BY r.REGION, q.FISCAL_QUARTER)
        SELECT S.REGION, S.FISCAL_QUARTER, S.NET, S.IMPLANT_NET, S.IMPLANT_GROSS, S.IMPLANT_COGS, T.QUOTA
        FROM S JOIN T ON T.REGION = S.REGION AND T.FISCAL_QUARTER = S.FISCAL_QUARTER""")
    accounts = conn.query(f"""
        SELECT a.ACCOUNT_ID, a.ACCOUNT_NAME, r.REGION, a.ANNUAL_IMPLANT_PROCEDURES, SUM(s.IMPLANT_PROCEDURES) AS OUR_PROCEDURES
        FROM {DB}.ACCOUNTS a JOIN {DB}.REPS r ON r.REP_ID = a.REP_ID JOIN {DB}.SALES s ON s.ACCOUNT_ID = a.ACCOUNT_ID
        WHERE s.FISCAL_QUARTER LIKE 'FY26%'
        GROUP BY a.ACCOUNT_ID, a.ACCOUNT_NAME, r.REGION, a.ANNUAL_IMPLANT_PROCEDURES""")
    for c in ["NET", "IMPLANT_NET", "IMPLANT_GROSS", "IMPLANT_COGS", "QUOTA"]:
        trend[c] = trend[c].astype(float)
    for c in ["ANNUAL_IMPLANT_PROCEDURES", "OUR_PROCEDURES"]:
        accounts[c] = accounts[c].astype(float)
    return trend, accounts


trend, accounts = load()
trend = trend.assign(
    ATTAINMENT=100 * trend.NET / trend.QUOTA,
    DISCOUNT=100 * (1 - trend.IMPLANT_NET / trend.IMPLANT_GROSS),
    MARGIN=100 * (1 - trend.IMPLANT_COGS / trend.IMPLANT_NET),
)

st.title("Implant commercial performance")
st.caption("Synthetic data. The fiscal year runs October to September.")
regions = sorted(trend.REGION.unique())
focus = st.selectbox("Region to highlight", regions, index=regions.index("Southeast"))


def totals(year):
    t = trend[(trend.REGION == focus) & trend.FISCAL_QUARTER.str.startswith(year)][["NET", "IMPLANT_NET", "IMPLANT_GROSS", "IMPLANT_COGS", "QUOTA"]].sum()
    return t.NET, 100 * t.NET / t.QUOTA, 100 * (1 - t.IMPLANT_COGS / t.IMPLANT_NET), 100 * (1 - t.IMPLANT_NET / t.IMPLANT_GROSS)


now, prior = totals("FY26"), totals("FY25")
c1, c2, c3, c4 = st.columns(4)
c1.metric(f"{focus} FY26 net revenue", f"${now[0] / 1e6:.1f}M", f"{100 * (now[0] / prior[0] - 1):.1f}% vs FY25")
c2.metric("Quota attainment", f"{now[1]:.1f}%", f"{now[1] - prior[1]:.1f} pts vs FY25")
c3.metric("Implant gross margin", f"{now[2]:.1f}%", f"{now[2] - prior[2]:.1f} pts vs FY25")
c4.metric("Implant discount off list", f"{now[3]:.1f}%", f"{now[3] - prior[3]:.1f} pts vs FY25", delta_color="inverse")


def highlight(col, title):
    """One blue line for the chosen region, gray for the rest."""
    return (
        alt.Chart(trend, title=title).mark_line(strokeWidth=2, point=True).encode(
            x=alt.X("FISCAL_QUARTER:N", title=None, axis=alt.Axis(labelAngle=0)),
            y=alt.Y(f"{col}:Q", title="Percent", scale=alt.Scale(zero=False)),
            detail="REGION:N",
            color=alt.condition(alt.datum.REGION == focus, alt.value(BLUE), alt.value(GRAY)),
            order=alt.Order("FISCAL_QUARTER:N"),
            tooltip=["REGION", "FISCAL_QUARTER", alt.Tooltip(f"{col}:Q", format=".1f")],
        ).properties(height=280)
    )


st.caption(f"Blue is {focus}. Gray lines are the other regions; hover to identify them.")
st.altair_chart(highlight("ATTAINMENT", "Quota attainment by quarter"), use_container_width=True)
left, right = st.columns(2)
left.altair_chart(highlight("DISCOUNT", "Implant discount off list price"), use_container_width=True)
right.altair_chart(highlight("MARGIN", "Implant gross margin"), use_container_width=True)

st.subheader("White space: 700+ implant procedures a year, lowest FY26 procedure share (all regions)")
big = accounts[accounts.ANNUAL_IMPLANT_PROCEDURES >= 700].copy()
big["PROCEDURE_SHARE_PCT"] = (100 * big.OUR_PROCEDURES / big.ANNUAL_IMPLANT_PROCEDURES).round(1)
st.dataframe(big.sort_values("PROCEDURE_SHARE_PCT").head(10), use_container_width=True)
with st.expander("View the quarterly data"):
    st.dataframe(trend.sort_values(["REGION", "FISCAL_QUARTER"]), use_container_width=True)
*
Üâ’Ÿ d6fd377ff628f87f627f5e902d17af3c
Ù"
	README.md∫"# Orthopedic implant commercial analytics demo on Snowflake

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
*
Üâ’Ÿ 3b75b54931586477b77aa3c0da0e161f
†
.snowflake/settings.json◊{
  "notebookSettings": {
    "idleAutoShutdownTimeSeconds": 900,
    "externalAccessIntegrations": [],
    "serviceDefaults": {
      "runtime": "V3-CPU-PY3.12",
      "runtimeImage": "",
      "computePool": "SYSTEM_COMPUTE_POOL_CPU",
      "idleTimeoutSec": 86400,
      "externalAccessIntegrations": [],
      "artifactRepositories": [
        "SNOWFLAKE.SNOWPARK.PYPI_SHARED_REPOSITORY"
      ],
      "isGpuRuntime": false,
      "pythonVersion": "3.12"
    }
  }
}*
°◊’Ÿ efb51d473eae611a23851d23dac1f183
ëV
data/accounts.csvœUaccount_id,account_name,account_type,state,rep_id,bed_count,annual_implant_procedures,gpo
A001,Pinecrest Regional Hospital,Hospital,MA,R01,120,196,ClearPath Alliance
A002,Maple University Hospital,Hospital,NY,R02,610,1359,ClearPath Alliance
A003,Maple Medical Center,Hospital,PA,R03,230,370,Meridian Buying Group
A004,Eastgate University Hospital,Hospital,GA,R04,210,413,Meridian Buying Group
A005,Alder Community Hospital,Hospital,FL,R05,180,336,None
A006,Eastgate General Hospital,Hospital,TN,R06,620,1388,Meridian Buying Group
A007,Larkspur Regional Hospital,Hospital,WI,R07,230,484,None
A008,Ridgeway Medical Center,Hospital,IN,R08,460,763,ClearPath Alliance
A009,Oakridge Medical Center,Hospital,MN,R09,220,531,ClearPath Alliance
A010,Oakridge University Hospital,Hospital,OK,R10,310,683,ClearPath Alliance
A011,Northfield Community Hospital,Hospital,TX,R11,630,1285,Unity Purchasing
A012,Birch General Hospital,Hospital,AZ,R12,560,1437,Unity Purchasing
A013,Alder Medical Center,Hospital,CA,R13,370,837,Unity Purchasing
A014,Valewood University Hospital,Hospital,NV,R14,570,1450,ClearPath Alliance
A015,Westbrook Medical Center,Hospital,OR,R15,180,322,ClearPath Alliance
A016,Westbrook Regional Hospital,Hospital,ME,R01,200,496,ClearPath Alliance
A017,Juniper University Hospital,Hospital,CT,R02,330,607,None
A018,Larkspur Community Hospital,Hospital,PA,R03,400,768,Unity Purchasing
A019,Stonebrook Community Hospital,Hospital,SC,R04,300,489,None
A020,Copper Regional Hospital,Hospital,FL,R05,460,932,ClearPath Alliance
A021,Lakemont University Hospital,Hospital,NC,R06,480,1051,Meridian Buying Group
A022,Valewood Medical Center,Hospital,WI,R07,600,1419,None
A023,Windmere Regional Hospital,Hospital,IN,R08,330,529,Meridian Buying Group
A024,Silverleaf University Hospital,Hospital,MN,R09,460,928,Meridian Buying Group
A025,Valewood Community Hospital,Hospital,OK,R10,370,781,Meridian Buying Group
A026,Fairhaven Medical Center,Hospital,TX,R11,200,392,Unity Purchasing
A027,Kestrel Medical Center,Hospital,NM,R12,270,586,Unity Purchasing
A028,Copper Medical Center,Hospital,CA,R13,150,306,None
A029,Willow Regional Hospital,Hospital,NV,R14,380,806,Meridian Buying Group
A030,Westbrook General Hospital,Hospital,OR,R15,420,851,ClearPath Alliance
A031,Birch Medical Center,Hospital,NH,R01,340,720,Unity Purchasing
A032,Willow Community Hospital,Hospital,NY,R02,550,1252,ClearPath Alliance
A033,Windmere Medical Center,Hospital,NJ,R03,280,559,Unity Purchasing
A034,Eastgate Medical Center,Hospital,SC,R04,610,1488,ClearPath Alliance
A035,Copper University Hospital,Hospital,FL,R05,360,790,Meridian Buying Group
A036,Juniper Medical Center,Hospital,TN,R06,170,351,ClearPath Alliance
A037,Kestrel Community Hospital,Hospital,IL,R07,150,249,ClearPath Alliance
A038,Ridgeway University Hospital,Hospital,IN,R08,600,1027,None
A039,Valewood General Hospital,Hospital,MI,R09,550,905,Unity Purchasing
A040,Lakemont Regional Hospital,Hospital,TX,R10,240,443,Unity Purchasing
A041,Windmere General Hospital,Hospital,TX,R11,230,503,Unity Purchasing
A042,Copper Community Hospital,Hospital,AZ,R12,140,267,None
A043,Quarry University Hospital,Hospital,CA,R13,340,751,Unity Purchasing
A044,Quarry Community Hospital,Hospital,CA,R14,420,688,None
A045,Summit University Hospital,Hospital,OR,R15,570,940,Unity Purchasing
A046,Hawthorn Regional Hospital,Hospital,MA,R01,160,356,Unity Purchasing
A047,Summit Community Hospital,Hospital,NY,R02,580,1390,Meridian Buying Group
A048,Pinecrest Medical Center,Hospital,PA,R03,440,746,ClearPath Alliance
A049,Thornhill Community Hospital,Hospital,GA,R04,540,1040,None
A050,Silverleaf General Hospital,Hospital,FL,R05,600,1056,Unity Purchasing
A051,Quarry Medical Center,Hospital,TN,R06,190,483,ClearPath Alliance
A052,Crestview Medical Center,Hospital,IL,R07,590,1331,Unity Purchasing
A053,Thornhill Regional Hospital,Hospital,IN,R08,200,486,ClearPath Alliance
A054,Harborline Medical Center,Hospital,IA,R09,470,853,Unity Purchasing
A055,Thornhill General Hospital,Hospital,TX,R10,430,1011,ClearPath Alliance
A056,Crestview Regional Hospital,Hospital,LA,R11,210,363,Unity Purchasing
A057,Silverleaf Medical Center,Hospital,AZ,R12,570,1386,ClearPath Alliance
A058,Alder General Hospital,Hospital,CA,R13,200,395,Meridian Buying Group
A059,Cedar Community Hospital,Hospital,NV,R14,500,1188,Meridian Buying Group
A060,Thornhill Medical Center,Hospital,WA,R15,300,499,Meridian Buying Group
A061,Granite Community Hospital,Hospital,NH,R01,400,939,Unity Purchasing
A062,Westbrook University Hospital,Hospital,NY,R02,200,479,Meridian Buying Group
A063,Quarry General Hospital,Hospital,NJ,R03,650,1650,Meridian Buying Group
A064,Stonebrook General Hospital,Hospital,GA,R04,520,1207,ClearPath Alliance
A065,Lakemont Medical Center,Hospital,FL,R05,330,539,Meridian Buying Group
A066,Lakemont General Hospital,Hospital,NC,R06,150,322,Meridian Buying Group
A067,Stonebrook Medical Center,Hospital,WI,R07,110,277,ClearPath Alliance
A068,Summit Regional Hospital,Hospital,IN,R08,110,285,Unity Purchasing
A069,Hawthorn Community Hospital,Hospital,MI,R09,610,1537,Unity Purchasing
A070,Maple General Hospital,Hospital,TX,R10,630,1480,Unity Purchasing
A071,Granite General Hospital,Hospital,TX,R11,180,344,Unity Purchasing
A072,Lakemont Community Hospital,Hospital,AZ,R12,230,381,None
A073,Harborline University Hospital,Hospital,CA,R13,240,443,ClearPath Alliance
A074,Westbrook Community Hospital,Hospital,CA,R14,220,379,ClearPath Alliance
A075,Alder University Hospital,Hospital,OR,R15,160,284,ClearPath Alliance
A076,Eastgate Regional Hospital,Hospital,MA,R01,470,876,Unity Purchasing
A077,Maple Community Hospital,Hospital,CT,R02,450,961,Meridian Buying Group
A078,Kestrel Regional Hospital,Hospital,PA,R03,580,1032,Unity Purchasing
A079,Copper General Hospital,Hospital,GA,R04,640,1626,None
A080,Fairhaven University Hospital,Hospital,FL,R05,210,442,ClearPath Alliance
A081,Northfield University Hospital,Hospital,NC,R06,540,1034,ClearPath Alliance
A082,Thornhill University Hospital,Hospital,WI,R07,150,364,Meridian Buying Group
A083,Ridgeway Community Hospital,Hospital,IN,R08,640,1217,Unity Purchasing
A084,Stonebrook Regional Hospital,Hospital,MI,R09,320,702,Unity Purchasing
A085,Oakridge Regional Hospital,Hospital,OK,R10,260,439,None
A086,Juniper General Hospital,Hospital,LA,R11,340,639,Meridian Buying Group
A087,Fairhaven General Hospital,Hospital,AZ,R12,220,504,Meridian Buying Group
A088,Silverleaf Community Hospital,Hospital,CA,R13,540,1381,ClearPath Alliance
A089,Cedar University Hospital,Hospital,CA,R14,410,884,Unity Purchasing
A090,Willow University Hospital,Hospital,WA,R15,350,780,Unity Purchasing
A091,Northfield Orthopedic Hospital,Orthopedic Specialty Hospital,MA,R01,70,1174,Unity Purchasing
A092,Fairhaven Orthopedic Hospital,Orthopedic Specialty Hospital,CT,R02,40,1402,ClearPath Alliance
A093,Eastgate Orthopedic Hospital,Orthopedic Specialty Hospital,NJ,R03,80,1300,ClearPath Alliance
A094,Ridgeway Orthopedic Hospital,Orthopedic Specialty Hospital,GA,R04,50,1345,ClearPath Alliance
A095,Larkspur Orthopedic Hospital,Orthopedic Specialty Hospital,FL,R05,30,1355,Meridian Buying Group
A096,Quarry Orthopedic Hospital,Orthopedic Specialty Hospital,NC,R06,60,1033,ClearPath Alliance
A097,Harborline Orthopedic Hospital,Orthopedic Specialty Hospital,WI,R07,50,833,ClearPath Alliance
A098,Kestrel Orthopedic Hospital,Orthopedic Specialty Hospital,IN,R08,50,757,ClearPath Alliance
A099,Birch Orthopedic Hospital,Orthopedic Specialty Hospital,MI,R09,50,826,ClearPath Alliance
A100,Juniper Orthopedic Hospital,Orthopedic Specialty Hospital,OK,R10,80,771,ClearPath Alliance
A101,Stonebrook Orthopedic Hospital,Orthopedic Specialty Hospital,TX,R11,70,1417,ClearPath Alliance
A102,Valewood Orthopedic Hospital,Orthopedic Specialty Hospital,NM,R12,80,928,ClearPath Alliance
A103,Thornhill Orthopedic Hospital,Orthopedic Specialty Hospital,CA,R13,60,1305,ClearPath Alliance
A104,Copper Orthopedic Hospital,Orthopedic Specialty Hospital,CA,R14,40,974,Unity Purchasing
A105,Lakemont Orthopedic Hospital,Orthopedic Specialty Hospital,OR,R15,60,1499,ClearPath Alliance
A106,Hawthorn Outpatient Surgery,ASC,MA,R01,0,287,None
A107,Oakridge Surgery Center,ASC,CT,R02,0,478,Unity Purchasing
A108,Juniper Surgery Center,ASC,PA,R03,0,477,Meridian Buying Group
A109,Larkspur Surgery Center,ASC,GA,R04,0,177,Unity Purchasing
A110,Valewood Outpatient Surgery,ASC,FL,R05,0,332,Unity Purchasing
A111,Windmere Surgery Center,ASC,TN,R06,0,252,Meridian Buying Group
A112,Crestview Surgery Center,ASC,WI,R07,0,449,ClearPath Alliance
A113,Thornhill Surgery Center,ASC,IN,R08,0,394,Unity Purchasing
A114,Maple Surgery Center,ASC,MI,R09,0,341,Meridian Buying Group
A115,Eastgate Outpatient Surgery,ASC,OK,R10,0,370,ClearPath Alliance
A116,Fairhaven Surgery Center,ASC,LA,R11,0,203,Unity Purchasing
A117,Juniper Outpatient Surgery,ASC,AZ,R12,0,291,ClearPath Alliance
A118,Valewood Surgery Center,ASC,CA,R13,0,257,ClearPath Alliance
A119,Larkspur Outpatient Surgery,ASC,CA,R14,0,383,None
A120,Eastgate Surgery Center,ASC,OR,R15,0,256,Unity Purchasing
A121,Harborline Surgery Center,ASC,NH,R01,0,174,Meridian Buying Group
A122,Kestrel Surgery Center,ASC,CT,R02,0,412,Unity Purchasing
A123,Harborline Outpatient Surgery,ASC,PA,R03,0,434,None
A124,Quarry Outpatient Surgery,ASC,SC,R04,0,379,Meridian Buying Group
A125,Stonebrook Surgery Center,ASC,FL,R05,0,277,Unity Purchasing
A126,Westbrook Surgery Center,ASC,NC,R06,0,177,Unity Purchasing
A127,Fairhaven Outpatient Surgery,ASC,IL,R07,0,333,Unity Purchasing
A128,Willow Surgery Center,ASC,IN,R08,0,470,Unity Purchasing
A129,Alder Surgery Center,ASC,MN,R09,0,298,ClearPath Alliance
A130,Copper Surgery Center,ASC,TX,R10,0,210,Unity Purchasing
A131,Stonebrook Outpatient Surgery,ASC,TX,R11,0,338,ClearPath Alliance
A132,Quarry Surgery Center,ASC,NM,R12,0,375,None
A133,Oakridge Outpatient Surgery,ASC,CA,R13,0,272,Meridian Buying Group
A134,Birch Outpatient Surgery,ASC,CA,R14,0,372,Unity Purchasing
A135,Alder Outpatient Surgery,ASC,OR,R15,0,457,None
A136,Pinecrest Outpatient Surgery,ASC,ME,R01,0,396,ClearPath Alliance
A137,Willow Outpatient Surgery,ASC,CT,R02,0,374,ClearPath Alliance
A138,Hawthorn Surgery Center,ASC,PA,R03,0,156,Meridian Buying Group
A139,Silverleaf Outpatient Surgery,ASC,SC,R04,0,305,Meridian Buying Group
A140,Cedar Surgery Center,ASC,FL,R05,0,198,Unity Purchasing
A141,Granite Surgery Center,ASC,NC,R06,0,510,None
A142,Kestrel Outpatient Surgery,ASC,WI,R07,0,417,None
A143,Cedar Outpatient Surgery,ASC,OH,R08,0,499,Unity Purchasing
A144,Summit Surgery Center,ASC,MN,R09,0,234,None
A145,Westbrook Outpatient Surgery,ASC,TX,R10,0,279,ClearPath Alliance
A146,Crestview Outpatient Surgery,ASC,TX,R11,0,336,Unity Purchasing
A147,Summit Outpatient Surgery,ASC,AZ,R12,0,486,ClearPath Alliance
A148,Ridgeway Outpatient Surgery,ASC,CA,R13,0,491,Meridian Buying Group
A149,Pinecrest Surgery Center,ASC,CA,R14,0,423,Meridian Buying Group
A150,Ridgeway Surgery Center,ASC,WA,R15,0,293,None
*
Üâ’Ÿ f24ef67abd268660292a039538476185
µ
data/fiscal_quarters.csvÏfiscal_quarter,fiscal_year,quarter_number,quarter_start,quarter_end
FY25-Q1,FY25,1,2024-10-01,2024-12-31
FY25-Q2,FY25,2,2025-01-01,2025-03-31
FY25-Q3,FY25,3,2025-04-01,2025-06-30
FY25-Q4,FY25,4,2025-07-01,2025-09-30
FY26-Q1,FY26,5,2025-10-01,2025-12-31
FY26-Q2,FY26,6,2026-01-01,2026-03-31
FY26-Q3,FY26,7,2026-04-01,2026-06-30
FY26-Q4,FY26,8,2026-07-01,2026-09-30
*
Üâ’Ÿ 965b74fb1207baae0379640bf3e1fd15
Íó
data/opportunities.csv¢óopportunity_id,account_id,rep_id,product_id,created_date,expected_close_date,stage,amount,competitor,loss_reason
OP0001,A141,R06,CAP-100,2025-01-19,2025-06-14,Closed Lost,650000,VantaOrtho,Competitor
OP0002,A138,R03,CAP-100,2025-05-04,2025-11-22,Closed Won,650000,VantaOrtho,
OP0003,A065,R05,CAP-200,2025-08-05,2025-11-10,Closed Won,180000,None identified,
OP0004,A125,R05,CAP-200,2026-01-25,2026-04-18,Closed Lost,180000,Corvane Medical,Budget delayed
OP0005,A133,R13,CAP-200,2025-09-12,2026-03-24,Closed Lost,180000,VantaOrtho,Competitor
OP0006,A084,R09,CAP-100,2025-01-15,2025-05-22,Closed Won,650000,Corvane Medical,
OP0007,A121,R01,CAP-300,2025-06-26,2025-12-27,Closed Lost,45000,VantaOrtho,No decision
OP0008,A052,R07,CAP-300,2026-06-24,2026-08-24,Closed Won,45000,None identified,
OP0009,A036,R06,CAP-100,2025-02-19,2025-10-04,Closed Won,650000,None identified,
OP0010,A031,R01,CAP-300,2025-03-31,2025-10-31,Closed Won,45000,None identified,
OP0011,A024,R09,CAP-100,2025-04-13,2025-10-04,Closed Lost,650000,VantaOrtho,No decision
OP0012,A009,R09,CAP-200,2025-11-06,2026-05-19,Closed Won,180000,VantaOrtho,
OP0013,A136,R01,CAP-100,2026-01-23,2026-04-05,Closed Lost,650000,Corvane Medical,Competitor
OP0014,A004,R04,CAP-100,2026-04-28,2026-08-01,Closed Lost,650000,None identified,Price
OP0015,A024,R09,CAP-100,2026-04-22,2026-09-15,Closed Lost,650000,VantaOrtho,Price
OP0016,A019,R04,CAP-100,2025-02-22,2025-05-28,Closed Won,650000,Corvane Medical,
OP0017,A037,R07,CAP-200,2025-08-19,2026-03-05,Closed Lost,180000,VantaOrtho,Price
OP0018,A119,R14,CAP-300,2026-03-05,2026-08-17,Closed Lost,45000,None identified,Price
OP0019,A082,R07,CAP-300,2026-07-14,2027-02-09,Qualification,45000,VantaOrtho,
OP0020,A123,R03,CAP-100,2025-06-24,2026-02-13,Closed Lost,650000,None identified,No decision
OP0021,A006,R06,CAP-100,2026-01-13,2026-04-27,Closed Lost,650000,None identified,No decision
OP0022,A027,R12,CAP-300,2025-05-04,2025-12-25,Closed Lost,45000,Corvane Medical,Budget delayed
OP0023,A130,R10,CAP-300,2025-05-08,2025-10-30,Closed Won,45000,None identified,
OP0024,A059,R14,CAP-300,2026-09-14,2027-04-19,Value Analysis Committee,45000,VantaOrtho,
OP0025,A123,R03,CAP-200,2025-04-12,2025-09-27,Closed Won,180000,None identified,
OP0026,A130,R10,CAP-300,2025-10-28,2026-06-18,Closed Won,45000,Corvane Medical,
OP0027,A068,R08,CAP-300,2026-09-18,2027-03-09,Contracting,45000,None identified,
OP0028,A037,R07,CAP-100,2026-08-09,2026-11-16,Qualification,650000,VantaOrtho,
OP0029,A030,R15,CAP-100,2026-05-27,2026-12-20,Clinical Evaluation,650000,VantaOrtho,
OP0030,A044,R14,CAP-300,2025-12-18,2026-04-21,Closed Lost,45000,None identified,Price
OP0031,A108,R03,CAP-300,2025-07-25,2026-01-22,Closed Lost,45000,VantaOrtho,Competitor
OP0032,A150,R15,CAP-100,2025-11-02,2026-01-26,Closed Lost,650000,VantaOrtho,Budget delayed
OP0033,A048,R03,CAP-300,2025-10-20,2026-02-20,Closed Lost,45000,VantaOrtho,No decision
OP0034,A008,R08,CAP-100,2025-05-02,2025-07-05,Closed Lost,650000,None identified,Competitor
OP0035,A129,R09,CAP-200,2026-09-05,2027-01-12,Qualification,180000,VantaOrtho,
OP0036,A075,R15,CAP-100,2026-05-18,2026-11-23,Qualification,650000,None identified,
OP0037,A011,R11,CAP-300,2025-06-14,2025-09-29,Closed Lost,45000,VantaOrtho,Budget delayed
OP0038,A065,R05,CAP-100,2025-02-08,2025-08-19,Closed Lost,650000,VantaOrtho,Competitor
OP0039,A014,R14,CAP-100,2026-06-08,2027-01-04,Qualification,650000,None identified,
OP0040,A002,R02,CAP-100,2026-04-26,2026-07-18,Closed Lost,650000,Corvane Medical,Competitor
OP0041,A028,R13,CAP-300,2026-01-20,2026-08-31,Closed Won,45000,None identified,
OP0042,A114,R09,CAP-200,2025-07-24,2025-10-22,Closed Won,180000,VantaOrtho,
OP0043,A040,R10,CAP-100,2026-06-27,2027-01-14,Contracting,650000,VantaOrtho,
OP0044,A058,R13,CAP-300,2025-03-18,2025-08-07,Closed Lost,45000,VantaOrtho,Budget delayed
OP0045,A014,R14,CAP-100,2025-09-23,2026-05-06,Closed Lost,650000,VantaOrtho,Competitor
OP0046,A029,R14,CAP-300,2026-09-11,2026-12-21,Contracting,45000,VantaOrtho,
OP0047,A055,R10,CAP-300,2026-05-04,2026-07-20,Closed Lost,45000,VantaOrtho,Competitor
OP0048,A099,R09,CAP-300,2026-01-26,2026-04-30,Closed Lost,45000,Corvane Medical,Price
OP0049,A112,R07,CAP-200,2025-11-07,2026-07-02,Closed Lost,180000,None identified,Competitor
OP0050,A087,R12,CAP-200,2025-04-06,2025-10-02,Closed Won,180000,Corvane Medical,
OP0051,A012,R12,CAP-300,2025-03-28,2025-06-18,Closed Lost,45000,VantaOrtho,Price
OP0052,A046,R01,CAP-200,2025-06-05,2025-08-07,Closed Won,180000,None identified,
OP0053,A084,R09,CAP-300,2026-06-06,2026-08-26,Closed Won,45000,None identified,
OP0054,A004,R04,CAP-100,2026-04-28,2026-11-29,Qualification,650000,None identified,
OP0055,A094,R04,CAP-200,2026-09-04,2027-02-06,Value Analysis Committee,180000,VantaOrtho,
OP0056,A143,R08,CAP-200,2025-08-10,2026-03-16,Closed Lost,180000,VantaOrtho,Competitor
OP0057,A122,R02,CAP-300,2025-04-16,2025-10-29,Closed Lost,45000,None identified,Competitor
OP0058,A002,R02,CAP-100,2025-08-02,2025-11-14,Closed Lost,650000,Corvane Medical,Competitor
OP0059,A069,R09,CAP-100,2025-11-03,2026-05-29,Closed Lost,650000,VantaOrtho,No decision
OP0060,A065,R05,CAP-200,2025-02-23,2025-09-17,Closed Lost,180000,VantaOrtho,Competitor
OP0061,A041,R11,CAP-300,2025-03-20,2025-07-15,Closed Lost,45000,VantaOrtho,Budget delayed
OP0062,A133,R13,CAP-300,2026-09-27,2027-05-05,Qualification,45000,None identified,
OP0063,A129,R09,CAP-100,2026-04-22,2026-09-13,Closed Lost,650000,Corvane Medical,Competitor
OP0064,A114,R09,CAP-100,2025-04-18,2025-08-27,Closed Won,650000,VantaOrtho,
OP0065,A032,R02,CAP-300,2025-03-10,2025-09-15,Closed Won,45000,None identified,
OP0066,A145,R10,CAP-200,2026-05-06,2026-11-11,Contracting,180000,None identified,
OP0067,A104,R14,CAP-200,2026-06-16,2026-09-15,Closed Won,180000,VantaOrtho,
OP0068,A088,R13,CAP-200,2025-02-13,2025-07-29,Closed Won,180000,None identified,
OP0069,A038,R08,CAP-100,2025-08-10,2025-10-24,Closed Lost,650000,VantaOrtho,Competitor
OP0070,A003,R03,CAP-100,2025-08-25,2026-01-08,Closed Won,650000,Corvane Medical,
OP0071,A136,R01,CAP-200,2026-05-24,2026-07-25,Closed Won,180000,None identified,
OP0072,A099,R09,CAP-100,2025-03-19,2025-08-05,Closed Lost,650000,None identified,No decision
OP0073,A044,R14,CAP-200,2026-01-18,2026-08-09,Closed Lost,180000,Corvane Medical,Budget delayed
OP0074,A053,R08,CAP-300,2025-09-11,2026-04-08,Closed Lost,45000,Corvane Medical,Price
OP0075,A076,R01,CAP-300,2025-11-08,2026-05-03,Closed Lost,45000,VantaOrtho,Competitor
OP0076,A142,R07,CAP-100,2025-11-19,2026-04-06,Closed Lost,650000,VantaOrtho,Price
OP0077,A120,R15,CAP-200,2026-04-03,2026-10-28,Contracting,180000,VantaOrtho,
OP0078,A095,R05,CAP-200,2026-04-17,2026-11-14,Contracting,180000,None identified,
OP0079,A013,R13,CAP-200,2026-09-18,2027-01-16,Qualification,180000,Corvane Medical,
OP0080,A094,R04,CAP-300,2026-05-18,2026-09-17,Closed Lost,45000,None identified,Budget delayed
OP0081,A135,R15,CAP-100,2026-08-22,2027-01-06,Value Analysis Committee,650000,None identified,
OP0082,A027,R12,CAP-100,2026-03-01,2026-05-16,Closed Lost,650000,VantaOrtho,Price
OP0083,A130,R10,CAP-100,2025-05-31,2025-11-03,Closed Lost,650000,VantaOrtho,Budget delayed
OP0084,A128,R08,CAP-300,2026-07-02,2026-12-08,Contracting,45000,VantaOrtho,
OP0085,A015,R15,CAP-200,2026-05-27,2026-12-04,Contracting,180000,VantaOrtho,
OP0086,A141,R06,CAP-300,2025-01-19,2025-08-14,Closed Lost,45000,Corvane Medical,Competitor
OP0087,A038,R08,CAP-100,2026-08-16,2027-03-27,Contracting,650000,None identified,
OP0088,A096,R06,CAP-300,2026-01-23,2026-06-13,Closed Lost,45000,VantaOrtho,Price
OP0089,A062,R02,CAP-300,2026-07-06,2026-11-05,Value Analysis Committee,45000,VantaOrtho,
OP0090,A148,R13,CAP-300,2025-02-25,2025-06-03,Closed Lost,45000,None identified,No decision
OP0091,A008,R08,CAP-300,2026-08-23,2026-10-31,Qualification,45000,Corvane Medical,
OP0092,A073,R13,CAP-100,2026-07-07,2027-01-28,Value Analysis Committee,650000,VantaOrtho,
OP0093,A115,R10,CAP-100,2025-11-22,2026-05-13,Closed Lost,650000,VantaOrtho,No decision
OP0094,A062,R02,CAP-200,2026-01-11,2026-03-23,Closed Lost,180000,VantaOrtho,Competitor
OP0095,A109,R04,CAP-100,2025-02-05,2025-06-12,Closed Won,650000,Corvane Medical,
OP0096,A075,R15,CAP-300,2025-12-31,2026-03-08,Closed Lost,45000,VantaOrtho,Competitor
OP0097,A120,R15,CAP-200,2025-07-15,2025-11-19,Closed Won,180000,None identified,
OP0098,A064,R04,CAP-100,2026-08-26,2027-04-16,Clinical Evaluation,650000,Corvane Medical,
OP0099,A097,R07,CAP-100,2026-01-12,2026-05-18,Closed Lost,650000,VantaOrtho,Budget delayed
OP0100,A110,R05,CAP-300,2025-11-10,2026-07-04,Closed Lost,45000,VantaOrtho,Budget delayed
OP0101,A033,R03,CAP-300,2026-05-13,2026-07-14,Closed Lost,45000,VantaOrtho,Budget delayed
OP0102,A143,R08,CAP-100,2025-06-05,2025-09-09,Closed Lost,650000,None identified,No decision
OP0103,A136,R01,CAP-100,2025-12-14,2026-02-22,Closed Won,650000,None identified,
OP0104,A027,R12,CAP-200,2025-09-05,2026-04-08,Closed Lost,180000,None identified,Budget delayed
OP0105,A091,R01,CAP-300,2026-08-06,2026-11-15,Contracting,45000,None identified,
OP0106,A043,R13,CAP-300,2025-10-29,2026-04-28,Closed Won,45000,Corvane Medical,
OP0107,A063,R03,CAP-100,2025-07-23,2025-12-04,Closed Won,650000,VantaOrtho,
OP0108,A070,R10,CAP-300,2025-01-06,2025-05-06,Closed Won,45000,Corvane Medical,
OP0109,A054,R09,CAP-100,2025-09-20,2025-12-03,Closed Lost,650000,VantaOrtho,Competitor
OP0110,A038,R08,CAP-200,2025-08-04,2025-11-19,Closed Lost,180000,VantaOrtho,Price
OP0111,A149,R14,CAP-200,2026-06-30,2027-02-16,Contracting,180000,None identified,
OP0112,A126,R06,CAP-100,2026-06-26,2026-09-09,Closed Lost,650000,None identified,Budget delayed
OP0113,A051,R06,CAP-100,2026-05-21,2026-10-14,Clinical Evaluation,650000,VantaOrtho,
OP0114,A115,R10,CAP-300,2025-03-20,2025-07-13,Closed Won,45000,None identified,
OP0115,A080,R05,CAP-100,2025-03-27,2025-08-05,Closed Lost,650000,None identified,Price
OP0116,A046,R01,CAP-300,2025-12-12,2026-02-27,Closed Lost,45000,VantaOrtho,Price
OP0117,A108,R03,CAP-100,2025-04-29,2025-07-31,Closed Lost,650000,None identified,Competitor
OP0118,A142,R07,CAP-100,2025-09-26,2026-02-22,Closed Lost,650000,None identified,No decision
OP0119,A126,R06,CAP-200,2026-03-23,2026-09-03,Closed Lost,180000,VantaOrtho,Competitor
OP0120,A041,R11,CAP-300,2026-06-08,2026-08-16,Closed Lost,45000,None identified,Price
OP0121,A024,R09,CAP-200,2025-12-30,2026-03-01,Closed Won,180000,Corvane Medical,
OP0122,A056,R11,CAP-100,2026-08-01,2026-12-27,Value Analysis Committee,650000,Corvane Medical,
OP0123,A082,R07,CAP-100,2025-02-05,2025-06-11,Closed Won,650000,None identified,
OP0124,A149,R14,CAP-300,2025-07-18,2025-10-30,Closed Won,45000,None identified,
OP0125,A141,R06,CAP-100,2025-09-29,2026-04-07,Closed Lost,650000,None identified,Competitor
OP0126,A105,R15,CAP-300,2025-05-11,2025-09-09,Closed Won,45000,VantaOrtho,
OP0127,A108,R03,CAP-200,2025-04-22,2025-08-23,Closed Won,180000,Corvane Medical,
OP0128,A081,R06,CAP-200,2025-05-14,2025-07-24,Closed Lost,180000,Corvane Medical,No decision
OP0129,A065,R05,CAP-200,2025-11-11,2026-05-05,Closed Lost,180000,None identified,Budget delayed
OP0130,A015,R15,CAP-100,2026-05-13,2026-08-27,Closed Won,650000,VantaOrtho,
OP0131,A005,R05,CAP-200,2026-03-31,2026-11-15,Clinical Evaluation,180000,None identified,
OP0132,A023,R08,CAP-200,2025-04-05,2025-11-24,Closed Won,180000,VantaOrtho,
OP0133,A051,R06,CAP-100,2026-07-05,2027-01-13,Qualification,650000,VantaOrtho,
OP0134,A060,R15,CAP-100,2025-10-14,2026-05-20,Closed Won,650000,None identified,
OP0135,A141,R06,CAP-100,2025-08-27,2026-04-04,Closed Lost,650000,VantaOrtho,Budget delayed
OP0136,A027,R12,CAP-300,2026-04-06,2026-08-23,Closed Won,45000,Corvane Medical,
OP0137,A087,R12,CAP-100,2025-01-10,2025-06-19,Closed Lost,650000,VantaOrtho,Competitor
OP0138,A041,R11,CAP-200,2025-04-15,2025-11-15,Closed Lost,180000,None identified,Budget delayed
OP0139,A016,R01,CAP-100,2025-03-17,2025-09-23,Closed Won,650000,VantaOrtho,
OP0140,A122,R02,CAP-300,2025-07-26,2025-12-26,Closed Won,45000,None identified,
OP0141,A136,R01,CAP-100,2026-01-04,2026-07-25,Closed Lost,650000,VantaOrtho,Competitor
OP0142,A126,R06,CAP-300,2025-10-19,2026-03-09,Closed Lost,45000,None identified,Price
OP0143,A116,R11,CAP-100,2026-07-29,2027-01-30,Contracting,650000,None identified,
OP0144,A041,R11,CAP-100,2025-12-18,2026-06-08,Closed Lost,650000,VantaOrtho,Competitor
OP0145,A080,R05,CAP-100,2026-06-12,2026-09-08,Closed Lost,650000,VantaOrtho,Price
OP0146,A131,R11,CAP-100,2025-07-25,2026-01-23,Closed Lost,650000,None identified,No decision
OP0147,A132,R12,CAP-100,2026-07-13,2026-12-22,Clinical Evaluation,650000,None identified,
OP0148,A024,R09,CAP-200,2026-07-15,2027-03-01,Value Analysis Committee,180000,VantaOrtho,
OP0149,A091,R01,CAP-300,2025-06-07,2025-11-25,Closed Won,45000,VantaOrtho,
OP0150,A135,R15,CAP-100,2025-01-23,2025-03-31,Closed Lost,650000,None identified,No decision
OP0151,A072,R12,CAP-300,2025-10-05,2026-02-14,Closed Won,45000,VantaOrtho,
OP0152,A002,R02,CAP-300,2025-05-25,2025-08-31,Closed Won,45000,VantaOrtho,
OP0153,A060,R15,CAP-200,2026-02-23,2026-07-29,Closed Lost,180000,VantaOrtho,No decision
OP0154,A102,R12,CAP-300,2025-10-06,2026-04-09,Closed Won,45000,Corvane Medical,
OP0155,A017,R02,CAP-300,2026-05-20,2026-11-18,Contracting,45000,None identified,
OP0156,A150,R15,CAP-200,2025-07-26,2026-01-19,Closed Lost,180000,Corvane Medical,No decision
OP0157,A067,R07,CAP-100,2025-01-20,2025-04-01,Closed Won,650000,None identified,
OP0158,A104,R14,CAP-200,2026-08-09,2027-03-23,Qualification,180000,None identified,
OP0159,A106,R01,CAP-100,2026-07-01,2027-01-21,Qualification,650000,None identified,
OP0160,A089,R14,CAP-100,2026-02-25,2026-05-26,Closed Lost,650000,VantaOrtho,Competitor
OP0161,A106,R01,CAP-300,2026-01-09,2026-06-13,Closed Lost,45000,None identified,Price
OP0162,A127,R07,CAP-200,2025-09-30,2026-05-18,Closed Won,180000,None identified,
OP0163,A090,R15,CAP-200,2025-10-16,2026-05-18,Closed Won,180000,VantaOrtho,
OP0164,A075,R15,CAP-300,2025-03-04,2025-08-25,Closed Lost,45000,VantaOrtho,Competitor
OP0165,A037,R07,CAP-300,2025-04-11,2025-11-17,Closed Lost,45000,VantaOrtho,No decision
OP0166,A146,R11,CAP-300,2025-01-28,2025-08-24,Closed Lost,45000,None identified,Price
OP0167,A102,R12,CAP-100,2026-02-03,2026-06-15,Closed Lost,650000,VantaOrtho,Price
OP0168,A100,R10,CAP-100,2025-01-01,2025-04-10,Closed Won,650000,Corvane Medical,
OP0169,A148,R13,CAP-200,2025-01-03,2025-06-02,Closed Won,180000,Corvane Medical,
OP0170,A135,R15,CAP-200,2026-04-18,2026-06-24,Closed Lost,180000,Corvane Medical,No decision
OP0171,A143,R08,CAP-300,2026-06-22,2027-01-02,Contracting,45000,VantaOrtho,
OP0172,A149,R14,CAP-300,2025-10-16,2026-05-17,Closed Won,45000,None identified,
OP0173,A006,R06,CAP-300,2025-08-08,2025-11-10,Closed Lost,45000,None identified,Price
OP0174,A077,R02,CAP-300,2026-08-22,2026-12-12,Clinical Evaluation,45000,VantaOrtho,
OP0175,A123,R03,CAP-300,2025-07-14,2025-12-29,Closed Lost,45000,Corvane Medical,Price
OP0176,A133,R13,CAP-300,2025-02-15,2025-06-26,Closed Lost,45000,None identified,No decision
OP0177,A020,R05,CAP-200,2026-07-10,2026-09-16,Closed Lost,180000,VantaOrtho,Competitor
OP0178,A069,R09,CAP-300,2026-08-09,2026-11-03,Qualification,45000,VantaOrtho,
OP0179,A087,R12,CAP-200,2025-03-15,2025-06-10,Closed Won,180000,VantaOrtho,
OP0180,A124,R04,CAP-200,2025-08-13,2026-02-21,Closed Lost,180000,Corvane Medical,No decision
OP0181,A100,R10,CAP-100,2025-08-21,2026-01-08,Closed Won,650000,Corvane Medical,
OP0182,A025,R10,CAP-100,2026-08-10,2027-01-07,Qualification,650000,None identified,
OP0183,A042,R12,CAP-200,2025-12-17,2026-04-06,Closed Won,180000,Corvane Medical,
OP0184,A149,R14,CAP-100,2025-10-11,2026-03-08,Closed Won,650000,None identified,
OP0185,A113,R08,CAP-200,2026-09-03,2027-04-14,Clinical Evaluation,180000,None identified,
OP0186,A034,R04,CAP-100,2025-10-07,2026-03-06,Closed Won,650000,None identified,
OP0187,A113,R08,CAP-300,2025-08-20,2026-03-23,Closed Lost,45000,None identified,Budget delayed
OP0188,A065,R05,CAP-300,2025-09-16,2026-01-16,Closed Lost,45000,Corvane Medical,Budget delayed
OP0189,A032,R02,CAP-200,2025-09-02,2026-04-24,Closed Won,180000,VantaOrtho,
OP0190,A108,R03,CAP-100,2025-08-02,2026-01-19,Closed Lost,650000,Corvane Medical,No decision
OP0191,A001,R01,CAP-100,2025-09-07,2026-01-18,Closed Won,650000,VantaOrtho,
OP0192,A004,R04,CAP-200,2026-01-30,2026-05-18,Closed Won,180000,Corvane Medical,
OP0193,A083,R08,CAP-100,2025-09-16,2026-05-02,Closed Lost,650000,VantaOrtho,Competitor
OP0194,A147,R12,CAP-300,2025-05-21,2025-11-04,Closed Lost,45000,VantaOrtho,No decision
OP0195,A104,R14,CAP-300,2025-10-22,2026-02-15,Closed Lost,45000,VantaOrtho,Competitor
OP0196,A043,R13,CAP-300,2025-11-13,2026-02-20,Closed Lost,45000,Corvane Medical,Price
OP0197,A029,R14,CAP-300,2026-05-25,2027-01-14,Clinical Evaluation,45000,VantaOrtho,
OP0198,A113,R08,CAP-300,2025-12-06,2026-04-19,Closed Won,45000,Corvane Medical,
OP0199,A080,R05,CAP-300,2025-08-28,2026-01-26,Closed Lost,45000,VantaOrtho,Price
OP0200,A031,R01,CAP-300,2025-08-28,2026-04-06,Closed Won,45000,Corvane Medical,
OP0201,A133,R13,CAP-300,2025-09-28,2026-01-28,Closed Lost,45000,Corvane Medical,No decision
OP0202,A027,R12,CAP-100,2026-01-14,2026-03-15,Closed Won,650000,None identified,
OP0203,A076,R01,CAP-200,2025-10-08,2026-04-02,Closed Lost,180000,VantaOrtho,Price
OP0204,A077,R02,CAP-200,2026-08-16,2026-11-29,Contracting,180000,VantaOrtho,
OP0205,A030,R15,CAP-300,2026-06-02,2026-11-06,Value Analysis Committee,45000,None identified,
OP0206,A047,R02,CAP-100,2026-07-01,2026-11-05,Clinical Evaluation,650000,VantaOrtho,
OP0207,A112,R07,CAP-300,2026-09-14,2027-01-14,Qualification,45000,Corvane Medical,
OP0208,A037,R07,CAP-100,2025-05-01,2025-11-20,Closed Won,650000,VantaOrtho,
OP0209,A034,R04,CAP-200,2025-01-26,2025-08-14,Closed Lost,180000,None identified,No decision
OP0210,A089,R14,CAP-200,2025-08-20,2026-04-09,Closed Won,180000,VantaOrtho,
OP0211,A090,R15,CAP-100,2025-01-02,2025-06-22,Closed Lost,650000,VantaOrtho,Price
OP0212,A027,R12,CAP-300,2025-11-28,2026-03-30,Closed Lost,45000,VantaOrtho,Competitor
OP0213,A009,R09,CAP-200,2026-08-11,2026-11-22,Clinical Evaluation,180000,VantaOrtho,
OP0214,A118,R13,CAP-300,2026-02-20,2026-09-05,Closed Lost,45000,Corvane Medical,Competitor
OP0215,A116,R11,CAP-300,2025-01-02,2025-03-31,Closed Won,45000,None identified,
OP0216,A078,R03,CAP-100,2025-10-05,2026-05-01,Closed Won,650000,VantaOrtho,
OP0217,A143,R08,CAP-100,2025-05-21,2025-12-10,Closed Won,650000,Corvane Medical,
OP0218,A098,R08,CAP-300,2026-07-05,2027-02-15,Qualification,45000,None identified,
OP0219,A030,R15,CAP-300,2025-11-18,2026-06-13,Closed Lost,45000,VantaOrtho,Competitor
OP0220,A098,R08,CAP-200,2025-10-03,2026-04-21,Closed Won,180000,None identified,
OP0221,A130,R10,CAP-100,2025-09-13,2026-01-03,Closed Won,650000,VantaOrtho,
OP0222,A051,R06,CAP-200,2026-07-09,2026-11-16,Clinical Evaluation,180000,None identified,
OP0223,A067,R07,CAP-100,2026-02-25,2026-08-13,Closed Won,650000,None identified,
OP0224,A078,R03,CAP-200,2026-04-23,2026-11-21,Contracting,180000,VantaOrtho,
OP0225,A094,R04,CAP-100,2025-03-27,2025-09-02,Closed Lost,650000,Corvane Medical,No decision
OP0226,A114,R09,CAP-100,2025-06-01,2025-11-30,Closed Lost,650000,None identified,Budget delayed
OP0227,A115,R10,CAP-100,2026-06-03,2026-08-10,Closed Won,650000,None identified,
OP0228,A116,R11,CAP-100,2025-05-08,2025-11-03,Closed Won,650000,Corvane Medical,
OP0229,A059,R14,CAP-200,2026-03-28,2026-09-18,Closed Won,180000,None identified,
OP0230,A138,R03,CAP-300,2026-04-10,2026-11-14,Clinical Evaluation,45000,Corvane Medical,
OP0231,A033,R03,CAP-300,2025-04-23,2025-11-28,Closed Lost,45000,VantaOrtho,Competitor
OP0232,A036,R06,CAP-200,2026-09-04,2027-04-18,Clinical Evaluation,180000,VantaOrtho,
OP0233,A065,R05,CAP-200,2025-01-24,2025-05-27,Closed Lost,180000,VantaOrtho,Price
OP0234,A069,R09,CAP-100,2026-09-16,2026-12-19,Qualification,650000,VantaOrtho,
OP0235,A132,R12,CAP-300,2025-10-08,2026-02-27,Closed Lost,45000,Corvane Medical,No decision
OP0236,A091,R01,CAP-100,2026-06-13,2026-11-08,Qualification,650000,Corvane Medical,
OP0237,A094,R04,CAP-300,2026-04-08,2026-10-18,Clinical Evaluation,45000,Corvane Medical,
OP0238,A035,R05,CAP-100,2025-02-14,2025-05-17,Closed Lost,650000,VantaOrtho,Budget delayed
OP0239,A026,R11,CAP-200,2025-01-29,2025-07-07,Closed Lost,180000,Corvane Medical,Budget delayed
OP0240,A085,R10,CAP-200,2025-01-31,2025-05-20,Closed Lost,180000,VantaOrtho,Competitor
OP0241,A058,R13,CAP-100,2026-01-25,2026-05-21,Closed Lost,650000,None identified,Budget delayed
OP0242,A018,R03,CAP-300,2025-12-15,2026-05-10,Closed Won,45000,None identified,
OP0243,A064,R04,CAP-100,2026-05-06,2026-12-28,Qualification,650000,None identified,
OP0244,A142,R07,CAP-100,2026-06-30,2027-01-02,Contracting,650000,VantaOrtho,
OP0245,A141,R06,CAP-100,2025-03-04,2025-05-19,Closed Lost,650000,VantaOrtho,Competitor
OP0246,A038,R08,CAP-100,2025-06-13,2025-09-27,Closed Lost,650000,VantaOrtho,Budget delayed
OP0247,A101,R11,CAP-100,2025-08-05,2025-12-07,Closed Lost,650000,None identified,Budget delayed
OP0248,A071,R11,CAP-300,2025-08-12,2025-11-29,Closed Won,45000,Corvane Medical,
OP0249,A139,R04,CAP-100,2025-03-04,2025-06-12,Closed Won,650000,Corvane Medical,
OP0250,A090,R15,CAP-200,2025-02-04,2025-05-01,Closed Won,180000,None identified,
OP0251,A061,R01,CAP-100,2026-05-14,2026-10-30,Value Analysis Committee,650000,Corvane Medical,
OP0252,A053,R08,CAP-200,2025-01-26,2025-04-11,Closed Lost,180000,VantaOrtho,Price
OP0253,A021,R06,CAP-200,2026-07-12,2026-10-03,Clinical Evaluation,180000,VantaOrtho,
OP0254,A042,R12,CAP-300,2026-04-29,2026-12-14,Value Analysis Committee,45000,Corvane Medical,
OP0255,A074,R14,CAP-300,2026-06-16,2026-10-26,Contracting,45000,Corvane Medical,
OP0256,A053,R08,CAP-100,2025-06-24,2025-10-15,Closed Won,650000,VantaOrtho,
OP0257,A047,R02,CAP-300,2025-03-09,2025-08-28,Closed Lost,45000,VantaOrtho,Competitor
OP0258,A008,R08,CAP-100,2025-03-23,2025-09-21,Closed Lost,650000,None identified,No decision
OP0259,A097,R07,CAP-200,2025-10-09,2026-05-13,Closed Won,180000,VantaOrtho,
OP0260,A010,R10,CAP-300,2026-03-30,2026-09-06,Closed Won,45000,Corvane Medical,
OP0261,A062,R02,CAP-200,2025-06-06,2025-12-28,Closed Lost,180000,VantaOrtho,Competitor
OP0262,A027,R12,CAP-300,2025-02-06,2025-10-01,Closed Lost,45000,None identified,Competitor
OP0263,A096,R06,CAP-300,2026-04-28,2026-07-09,Closed Lost,45000,None identified,No decision
OP0264,A087,R12,CAP-100,2026-04-20,2026-07-17,Closed Won,650000,None identified,
OP0265,A027,R12,CAP-100,2026-02-07,2026-05-06,Closed Won,650000,None identified,
OP0266,A098,R08,CAP-100,2026-07-11,2026-10-18,Contracting,650000,None identified,
OP0267,A080,R05,CAP-300,2025-04-29,2025-12-11,Closed Won,45000,VantaOrtho,
OP0268,A030,R15,CAP-100,2025-09-23,2025-12-29,Closed Lost,650000,VantaOrtho,Budget delayed
OP0269,A119,R14,CAP-100,2025-07-09,2025-12-11,Closed Lost,650000,Corvane Medical,Budget delayed
OP0270,A100,R10,CAP-100,2026-07-14,2026-12-28,Clinical Evaluation,650000,VantaOrtho,
OP0271,A077,R02,CAP-100,2025-07-30,2026-03-07,Closed Lost,650000,None identified,Competitor
OP0272,A089,R14,CAP-200,2025-01-25,2025-06-10,Closed Lost,180000,None identified,No decision
OP0273,A031,R01,CAP-100,2025-09-06,2025-11-10,Closed Lost,650000,VantaOrtho,Competitor
OP0274,A089,R14,CAP-200,2026-02-07,2026-06-24,Closed Won,180000,None identified,
OP0275,A010,R10,CAP-100,2025-11-22,2026-07-12,Closed Lost,650000,VantaOrtho,Competitor
OP0276,A134,R14,CAP-300,2025-06-29,2025-09-08,Closed Lost,45000,None identified,No decision
OP0277,A037,R07,CAP-200,2025-10-16,2026-03-09,Closed Lost,180000,Corvane Medical,Budget delayed
OP0278,A091,R01,CAP-300,2025-01-04,2025-06-10,Closed Lost,45000,VantaOrtho,Competitor
OP0279,A119,R14,CAP-100,2026-07-04,2027-02-22,Value Analysis Committee,650000,None identified,
OP0280,A125,R05,CAP-100,2025-10-06,2026-05-01,Closed Lost,650000,VantaOrtho,Competitor
OP0281,A140,R05,CAP-300,2026-05-27,2026-11-11,Contracting,45000,None identified,
OP0282,A119,R14,CAP-100,2025-04-02,2025-06-16,Closed Won,650000,VantaOrtho,
OP0283,A146,R11,CAP-100,2025-02-07,2025-07-05,Closed Lost,650000,Corvane Medical,Budget delayed
OP0284,A126,R06,CAP-100,2026-07-20,2026-11-10,Clinical Evaluation,650000,VantaOrtho,
OP0285,A102,R12,CAP-100,2025-02-02,2025-09-20,Closed Lost,650000,Corvane Medical,Competitor
OP0286,A102,R12,CAP-200,2025-01-24,2025-08-29,Closed Lost,180000,VantaOrtho,Competitor
OP0287,A114,R09,CAP-200,2026-02-01,2026-05-26,Closed Won,180000,None identified,
OP0288,A061,R01,CAP-100,2025-03-29,2025-09-17,Closed Won,650000,Corvane Medical,
OP0289,A071,R11,CAP-100,2025-02-02,2025-07-22,Closed Won,650000,None identified,
OP0290,A129,R09,CAP-300,2025-08-28,2026-04-10,Closed Won,45000,Corvane Medical,
OP0291,A006,R06,CAP-100,2025-02-01,2025-05-15,Closed Lost,650000,VantaOrtho,Price
OP0292,A004,R04,CAP-100,2026-06-03,2026-12-01,Value Analysis Committee,650000,Corvane Medical,
OP0293,A036,R06,CAP-100,2025-05-22,2025-10-21,Closed Won,650000,None identified,
OP0294,A078,R03,CAP-100,2026-09-20,2027-03-08,Qualification,650000,Corvane Medical,
OP0295,A128,R08,CAP-200,2026-09-22,2026-12-25,Value Analysis Committee,180000,VantaOrtho,
OP0296,A081,R06,CAP-300,2026-01-06,2026-05-03,Closed Lost,45000,Corvane Medical,Price
OP0297,A012,R12,CAP-200,2026-03-09,2026-06-01,Closed Lost,180000,Corvane Medical,No decision
OP0298,A129,R09,CAP-100,2026-04-18,2026-08-02,Closed Won,650000,Corvane Medical,
OP0299,A145,R10,CAP-300,2025-11-05,2026-02-23,Closed Lost,45000,VantaOrtho,Competitor
OP0300,A141,R06,CAP-100,2026-07-19,2026-12-03,Clinical Evaluation,650000,VantaOrtho,
OP0301,A140,R05,CAP-100,2025-03-24,2025-09-15,Closed Won,650000,Corvane Medical,
OP0302,A051,R06,CAP-300,2026-05-11,2026-11-02,Value Analysis Committee,45000,VantaOrtho,
OP0303,A140,R05,CAP-300,2025-03-06,2025-07-19,Closed Won,45000,None identified,
OP0304,A126,R06,CAP-100,2026-02-09,2026-06-11,Closed Lost,650000,Corvane Medical,Competitor
OP0305,A026,R11,CAP-100,2025-03-27,2025-09-06,Closed Lost,650000,VantaOrtho,Competitor
OP0306,A096,R06,CAP-200,2025-03-23,2025-10-10,Closed Lost,180000,VantaOrtho,Budget delayed
OP0307,A146,R11,CAP-100,2026-01-28,2026-08-12,Closed Lost,650000,None identified,Price
OP0308,A003,R03,CAP-200,2025-02-11,2025-09-16,Closed Lost,180000,None identified,No decision
OP0309,A036,R06,CAP-300,2026-09-21,2027-01-09,Qualification,45000,VantaOrtho,
OP0310,A071,R11,CAP-100,2025-05-27,2025-09-14,Closed Lost,650000,Corvane Medical,No decision
OP0311,A033,R03,CAP-300,2025-12-25,2026-04-30,Closed Won,45000,VantaOrtho,
OP0312,A064,R04,CAP-200,2026-08-13,2026-12-15,Clinical Evaluation,180000,Corvane Medical,
OP0313,A136,R01,CAP-200,2026-06-24,2026-10-22,Clinical Evaluation,180000,None identified,
OP0314,A089,R14,CAP-100,2026-02-01,2026-04-08,Closed Won,650000,Corvane Medical,
OP0315,A133,R13,CAP-300,2025-02-02,2025-08-14,Closed Won,45000,None identified,
OP0316,A101,R11,CAP-300,2025-01-20,2025-08-11,Closed Won,45000,VantaOrtho,
OP0317,A065,R05,CAP-200,2025-11-15,2026-02-21,Closed Lost,180000,VantaOrtho,Competitor
OP0318,A075,R15,CAP-200,2025-05-07,2025-11-15,Closed Won,180000,None identified,
OP0319,A005,R05,CAP-100,2026-03-29,2026-09-09,Closed Lost,650000,VantaOrtho,Competitor
OP0320,A150,R15,CAP-100,2025-09-13,2025-12-30,Closed Won,650000,None identified,
OP0321,A041,R11,CAP-300,2025-03-19,2025-08-02,Closed Lost,45000,VantaOrtho,Price
OP0322,A010,R10,CAP-300,2025-10-28,2026-05-25,Closed Won,45000,VantaOrtho,
OP0323,A141,R06,CAP-300,2025-10-04,2026-02-26,Closed Lost,45000,VantaOrtho,Competitor
OP0324,A071,R11,CAP-100,2026-05-18,2026-11-04,Qualification,650000,None identified,
OP0325,A118,R13,CAP-300,2026-01-28,2026-04-22,Closed Won,45000,None identified,
OP0326,A021,R06,CAP-300,2025-02-22,2025-05-05,Closed Won,45000,VantaOrtho,
OP0327,A075,R15,CAP-200,2026-06-11,2026-09-15,Closed Won,180000,Corvane Medical,
OP0328,A124,R04,CAP-200,2025-12-02,2026-03-08,Closed Won,180000,Corvane Medical,
OP0329,A096,R06,CAP-300,2025-06-25,2025-12-15,Closed Won,45000,None identified,
OP0330,A143,R08,CAP-300,2025-10-02,2025-12-11,Closed Lost,45000,VantaOrtho,Competitor
OP0331,A009,R09,CAP-100,2025-02-25,2025-09-23,Closed Lost,650000,VantaOrtho,Competitor
OP0332,A070,R10,CAP-200,2025-05-30,2025-10-05,Closed Won,180000,VantaOrtho,
OP0333,A051,R06,CAP-200,2026-01-17,2026-06-12,Closed Won,180000,Corvane Medical,
OP0334,A107,R02,CAP-300,2026-01-30,2026-04-24,Closed Won,45000,VantaOrtho,
OP0335,A136,R01,CAP-200,2026-06-01,2027-01-01,Clinical Evaluation,180000,None identified,
OP0336,A114,R09,CAP-200,2026-06-22,2026-10-04,Contracting,180000,Corvane Medical,
OP0337,A074,R14,CAP-100,2026-02-02,2026-05-08,Closed Lost,650000,None identified,Competitor
OP0338,A026,R11,CAP-100,2025-10-11,2025-12-12,Closed Lost,650000,VantaOrtho,Budget delayed
OP0339,A053,R08,CAP-300,2025-07-26,2026-01-11,Closed Won,45000,None identified,
OP0340,A131,R11,CAP-200,2025-11-20,2026-03-12,Closed Lost,180000,VantaOrtho,Competitor
OP0341,A115,R10,CAP-100,2026-07-06,2026-12-10,Qualification,650000,Corvane Medical,
OP0342,A119,R14,CAP-200,2026-09-20,2027-03-07,Qualification,180000,VantaOrtho,
OP0343,A149,R14,CAP-100,2026-07-16,2027-01-23,Value Analysis Committee,650000,None identified,
OP0344,A021,R06,CAP-300,2025-05-29,2025-10-28,Closed Lost,45000,Corvane Medical,Price
OP0345,A078,R03,CAP-100,2025-05-15,2025-11-09,Closed Lost,650000,VantaOrtho,Budget delayed
OP0346,A102,R12,CAP-100,2025-04-19,2025-07-16,Closed Won,650000,VantaOrtho,
OP0347,A002,R02,CAP-100,2025-09-02,2026-02-15,Closed Won,650000,VantaOrtho,
OP0348,A145,R10,CAP-200,2025-10-25,2026-04-24,Closed Lost,180000,None identified,Price
OP0349,A149,R14,CAP-100,2025-06-21,2025-08-20,Closed Won,650000,Corvane Medical,
OP0350,A049,R04,CAP-100,2026-01-26,2026-05-27,Closed Lost,650000,VantaOrtho,Price
OP0351,A019,R04,CAP-300,2025-07-17,2026-02-06,Closed Won,45000,None identified,
OP0352,A034,R04,CAP-200,2025-03-03,2025-05-21,Closed Won,180000,None identified,
OP0353,A106,R01,CAP-100,2026-09-18,2026-12-01,Contracting,650000,Corvane Medical,
OP0354,A138,R03,CAP-200,2025-09-23,2025-12-26,Closed Won,180000,VantaOrtho,
OP0355,A093,R03,CAP-300,2026-05-20,2026-08-15,Closed Lost,45000,VantaOrtho,No decision
OP0356,A065,R05,CAP-300,2025-04-01,2025-06-10,Closed Won,45000,VantaOrtho,
OP0357,A063,R03,CAP-300,2025-11-17,2026-02-13,Closed Won,45000,VantaOrtho,
OP0358,A055,R10,CAP-200,2025-01-23,2025-04-25,Closed Lost,180000,VantaOrtho,Competitor
OP0359,A018,R03,CAP-300,2025-04-18,2025-08-05,Closed Lost,45000,Corvane Medical,No decision
OP0360,A142,R07,CAP-200,2025-01-26,2025-08-14,Closed Lost,180000,None identified,No decision
OP0361,A104,R14,CAP-100,2026-05-23,2026-09-01,Closed Won,650000,Corvane Medical,
OP0362,A121,R01,CAP-300,2025-07-13,2025-10-21,Closed Won,45000,VantaOrtho,
OP0363,A036,R06,CAP-300,2025-07-10,2026-01-14,Closed Won,45000,Corvane Medical,
OP0364,A077,R02,CAP-100,2025-05-11,2025-08-26,Closed Won,650000,VantaOrtho,
OP0365,A122,R02,CAP-100,2026-02-19,2026-09-17,Closed Lost,650000,None identified,No decision
OP0366,A079,R04,CAP-300,2026-07-12,2026-12-19,Contracting,45000,VantaOrtho,
OP0367,A112,R07,CAP-200,2026-04-17,2026-11-17,Value Analysis Committee,180000,None identified,
OP0368,A070,R10,CAP-200,2025-08-19,2025-11-15,Closed Won,180000,None identified,
OP0369,A021,R06,CAP-100,2025-04-05,2025-08-28,Closed Lost,650000,VantaOrtho,Competitor
OP0370,A060,R15,CAP-200,2026-04-25,2026-09-07,Closed Lost,180000,VantaOrtho,Competitor
OP0371,A035,R05,CAP-100,2026-05-12,2026-11-23,Contracting,650000,None identified,
OP0372,A087,R12,CAP-200,2026-03-01,2026-10-10,Contracting,180000,Corvane Medical,
OP0373,A118,R13,CAP-200,2025-05-30,2025-08-01,Closed Won,180000,None identified,
OP0374,A134,R14,CAP-100,2025-05-01,2025-09-11,Closed Lost,650000,None identified,No decision
OP0375,A022,R07,CAP-300,2025-02-06,2025-09-09,Closed Won,45000,None identified,
OP0376,A110,R05,CAP-100,2025-06-20,2026-01-20,Closed Lost,650000,Corvane Medical,No decision
OP0377,A065,R05,CAP-300,2025-08-03,2025-12-06,Closed Lost,45000,VantaOrtho,Price
OP0378,A141,R06,CAP-100,2025-01-01,2025-03-16,Closed Lost,650000,VantaOrtho,Competitor
OP0379,A067,R07,CAP-200,2025-12-30,2026-07-01,Closed Lost,180000,None identified,Competitor
OP0380,A143,R08,CAP-100,2026-07-15,2026-10-28,Value Analysis Committee,650000,None identified,
OP0381,A097,R07,CAP-200,2026-06-02,2027-01-18,Value Analysis Committee,180000,VantaOrtho,
OP0382,A093,R03,CAP-100,2025-01-18,2025-06-21,Closed Lost,650000,VantaOrtho,Competitor
OP0383,A056,R11,CAP-100,2025-07-18,2026-01-21,Closed Lost,650000,VantaOrtho,No decision
OP0384,A136,R01,CAP-300,2026-01-30,2026-09-25,Closed Won,45000,None identified,
OP0385,A134,R14,CAP-300,2025-01-08,2025-07-17,Closed Won,45000,Corvane Medical,
OP0386,A021,R06,CAP-200,2026-08-15,2026-11-14,Contracting,180000,VantaOrtho,
OP0387,A140,R05,CAP-200,2025-12-12,2026-03-14,Closed Lost,180000,Corvane Medical,No decision
OP0388,A054,R09,CAP-200,2026-05-03,2026-10-03,Clinical Evaluation,180000,Corvane Medical,
OP0389,A004,R04,CAP-300,2025-11-22,2026-02-16,Closed Won,45000,None identified,
OP0390,A002,R02,CAP-300,2026-08-19,2026-11-12,Clinical Evaluation,45000,Corvane Medical,
OP0391,A070,R10,CAP-100,2025-04-23,2025-09-04,Closed Lost,650000,None identified,No decision
OP0392,A067,R07,CAP-200,2025-10-22,2025-12-24,Closed Lost,180000,VantaOrtho,Competitor
OP0393,A079,R04,CAP-100,2026-02-01,2026-06-07,Closed Won,650000,Corvane Medical,
OP0394,A130,R10,CAP-200,2026-08-24,2027-01-07,Value Analysis Committee,180000,VantaOrtho,
OP0395,A095,R05,CAP-300,2026-07-02,2026-11-24,Qualification,45000,Corvane Medical,
OP0396,A102,R12,CAP-200,2025-04-09,2025-08-14,Closed Lost,180000,None identified,Price
OP0397,A109,R04,CAP-300,2025-07-19,2026-01-26,Closed Won,45000,Corvane Medical,
OP0398,A133,R13,CAP-300,2026-01-04,2026-04-01,Closed Lost,45000,VantaOrtho,Competitor
OP0399,A074,R14,CAP-200,2026-07-12,2027-02-23,Qualification,180000,Corvane Medical,
OP0400,A130,R10,CAP-300,2026-03-30,2026-11-23,Contracting,45000,None identified,
OP0401,A107,R02,CAP-200,2025-07-03,2025-09-07,Closed Lost,180000,None identified,No decision
OP0402,A147,R12,CAP-200,2026-02-08,2026-04-26,Closed Won,180000,None identified,
OP0403,A121,R01,CAP-100,2025-12-09,2026-03-16,Closed Lost,650000,VantaOrtho,Competitor
OP0404,A068,R08,CAP-200,2025-06-22,2025-12-14,Closed Lost,180000,Corvane Medical,Budget delayed
OP0405,A094,R04,CAP-300,2026-03-09,2026-08-31,Closed Won,45000,VantaOrtho,
OP0406,A128,R08,CAP-300,2025-04-13,2025-09-19,Closed Won,45000,None identified,
OP0407,A101,R11,CAP-300,2026-04-30,2026-10-09,Contracting,45000,Corvane Medical,
OP0408,A138,R03,CAP-100,2026-07-25,2026-10-19,Qualification,650000,None identified,
OP0409,A096,R06,CAP-100,2025-12-21,2026-04-10,Closed Lost,650000,VantaOrtho,Price
OP0410,A032,R02,CAP-300,2025-03-22,2025-08-29,Closed Lost,45000,None identified,Competitor
OP0411,A089,R14,CAP-100,2025-02-26,2025-09-18,Closed Won,650000,None identified,
OP0412,A113,R08,CAP-200,2025-02-10,2025-06-03,Closed Lost,180000,VantaOrtho,Competitor
OP0413,A120,R15,CAP-200,2025-11-13,2026-05-19,Closed Lost,180000,VantaOrtho,Budget delayed
OP0414,A147,R12,CAP-200,2025-07-29,2026-02-22,Closed Lost,180000,VantaOrtho,Competitor
OP0415,A097,R07,CAP-300,2025-07-31,2026-02-26,Closed Lost,45000,None identified,No decision
OP0416,A093,R03,CAP-100,2026-07-06,2026-09-07,Closed Lost,650000,VantaOrtho,Budget delayed
OP0417,A106,R01,CAP-300,2025-02-27,2025-07-04,Closed Won,45000,Corvane Medical,
OP0418,A065,R05,CAP-300,2026-02-22,2026-08-16,Closed Lost,45000,VantaOrtho,Competitor
OP0419,A047,R02,CAP-100,2026-01-13,2026-08-19,Closed Won,650000,VantaOrtho,
OP0420,A035,R05,CAP-300,2025-07-13,2025-10-28,Closed Lost,45000,None identified,Price
*
Üâ’Ÿ a8f114bcef63b5d9002a9181439143e3
…

data/products.csvá
product_id,product_name,product_type,product_family,list_price,unit_cost
CAP-100,Surgical Robot,Capital,Robotics and Navigation,650000,310000
CAP-200,Navigation System,Capital,Robotics and Navigation,180000,82000
CAP-300,Powered Instrument Console,Capital,Powered Instruments,45000,20000
KNE-010,"Primary Knee System, Cemented",Implant,Knees,7200,1450
KNE-020,"Primary Knee System, Cementless",Implant,Knees,8400,1750
KNE-030,Partial Knee System,Implant,Knees,5600,1200
KNE-040,Revision Knee System,Implant,Knees,14500,3300
HIP-010,Primary Hip System,Implant,Hips,7800,1550
HIP-020,Dual Mobility Hip System,Implant,Hips,9400,1950
HIP-030,Revision Hip System,Implant,Hips,15500,3600
SHO-010,Anatomic Shoulder System,Implant,Shoulders,8900,1900
SHO-020,Reverse Shoulder System,Implant,Shoulders,11200,2400
TRA-010,Hip Fracture Nail,Implant,Trauma,3100,700
TRA-020,Locking Plate Set,Implant,Trauma,2200,480
CON-010,Bone Cement Kit,Consumable,Surgical Consumables,240,75
CON-020,Saw Blade Set,Consumable,Surgical Consumables,190,52
CON-030,Pulse Lavage Kit,Consumable,Surgical Consumables,160,48
CON-040,Pin and Drill Kit,Consumable,Surgical Consumables,140,40
CON-050,Reamer Kit,Consumable,Surgical Consumables,380,120
CON-060,Robotic Tracker Kit,Consumable,Robotics and Navigation,950,240
*
Üâ’Ÿ f15140cdb203e118af3cc2940a67d27d
ú
data/quotas.csv‹quota_id,rep_id,fiscal_quarter,quota_amount
QT001,R01,FY25-Q1,1835000
QT002,R01,FY25-Q2,1815000
QT003,R01,FY25-Q3,1760000
QT004,R01,FY25-Q4,1935000
QT005,R01,FY26-Q1,2205000
QT006,R01,FY26-Q2,2035000
QT007,R01,FY26-Q3,2090000
QT008,R01,FY26-Q4,1820000
QT009,R02,FY25-Q1,2340000
QT010,R02,FY25-Q2,2505000
QT011,R02,FY25-Q3,2100000
QT012,R02,FY25-Q4,2460000
QT013,R02,FY26-Q1,2490000
QT014,R02,FY26-Q2,2280000
QT015,R02,FY26-Q3,2435000
QT016,R02,FY26-Q4,2105000
QT017,R03,FY25-Q1,2660000
QT018,R03,FY25-Q2,2960000
QT019,R03,FY25-Q3,2860000
QT020,R03,FY25-Q4,2910000
QT021,R03,FY26-Q1,3195000
QT022,R03,FY26-Q2,3085000
QT023,R03,FY26-Q3,2825000
QT024,R03,FY26-Q4,3225000
QT025,R04,FY25-Q1,2960000
QT026,R04,FY25-Q2,2800000
QT027,R04,FY25-Q3,2875000
QT028,R04,FY25-Q4,3110000
QT029,R04,FY26-Q1,3490000
QT030,R04,FY26-Q2,3345000
QT031,R04,FY26-Q3,3550000
QT032,R04,FY26-Q4,3400000
QT033,R05,FY25-Q1,2145000
QT034,R05,FY25-Q2,2215000
QT035,R05,FY25-Q3,2415000
QT036,R05,FY25-Q4,2850000
QT037,R05,FY26-Q1,3230000
QT038,R05,FY26-Q2,3205000
QT039,R05,FY26-Q3,2920000
QT040,R05,FY26-Q4,3210000
QT041,R06,FY25-Q1,2175000
QT042,R06,FY25-Q2,2140000
QT043,R06,FY25-Q3,2305000
QT044,R06,FY25-Q4,2330000
QT045,R06,FY26-Q1,2095000
QT046,R06,FY26-Q2,2345000
QT047,R06,FY26-Q3,2375000
QT048,R06,FY26-Q4,2245000
QT049,R07,FY25-Q1,1420000
QT050,R07,FY25-Q2,1545000
QT051,R07,FY25-Q3,1595000
QT052,R07,FY25-Q4,1525000
QT053,R07,FY26-Q1,2140000
QT054,R07,FY26-Q2,1565000
QT055,R07,FY26-Q3,1855000
QT056,R07,FY26-Q4,1850000
QT057,R08,FY25-Q1,2020000
QT058,R08,FY25-Q2,2075000
QT059,R08,FY25-Q3,1965000
QT060,R08,FY25-Q4,1915000
QT061,R08,FY26-Q1,2355000
QT062,R08,FY26-Q2,2320000
QT063,R08,FY26-Q3,2505000
QT064,R08,FY26-Q4,2355000
QT065,R09,FY25-Q1,2210000
QT066,R09,FY25-Q2,2660000
QT067,R09,FY25-Q3,2445000
QT068,R09,FY25-Q4,2720000
QT069,R09,FY26-Q1,2795000
QT070,R09,FY26-Q2,2960000
QT071,R09,FY26-Q3,3215000
QT072,R09,FY26-Q4,3055000
QT073,R10,FY25-Q1,1835000
QT074,R10,FY25-Q2,1940000
QT075,R10,FY25-Q3,2245000
QT076,R10,FY25-Q4,2440000
QT077,R10,FY26-Q1,2280000
QT078,R10,FY26-Q2,2415000
QT079,R10,FY26-Q3,2605000
QT080,R10,FY26-Q4,3000000
QT081,R11,FY25-Q1,1525000
QT082,R11,FY25-Q2,1515000
QT083,R11,FY25-Q3,1980000
QT084,R11,FY25-Q4,1775000
QT085,R11,FY26-Q1,2600000
QT086,R11,FY26-Q2,2115000
QT087,R11,FY26-Q3,2230000
QT088,R11,FY26-Q4,2020000
QT089,R12,FY25-Q1,1445000
QT090,R12,FY25-Q2,1505000
QT091,R12,FY25-Q3,1415000
QT092,R12,FY25-Q4,1595000
QT093,R12,FY26-Q1,1695000
QT094,R12,FY26-Q2,1835000
QT095,R12,FY26-Q3,1805000
QT096,R12,FY26-Q4,1875000
QT097,R13,FY25-Q1,1750000
QT098,R13,FY25-Q2,2065000
QT099,R13,FY25-Q3,1935000
QT100,R13,FY25-Q4,1895000
QT101,R13,FY26-Q1,2395000
QT102,R13,FY26-Q2,2235000
QT103,R13,FY26-Q3,2590000
QT104,R13,FY26-Q4,2555000
QT105,R14,FY25-Q1,2135000
QT106,R14,FY25-Q2,2520000
QT107,R14,FY25-Q3,2365000
QT108,R14,FY25-Q4,2355000
QT109,R14,FY26-Q1,2815000
QT110,R14,FY26-Q2,2610000
QT111,R14,FY26-Q3,2740000
QT112,R14,FY26-Q4,2655000
QT113,R15,FY25-Q1,1510000
QT114,R15,FY25-Q2,1490000
QT115,R15,FY25-Q3,1620000
QT116,R15,FY25-Q4,1560000
QT117,R15,FY26-Q1,1995000
QT118,R15,FY26-Q2,1770000
QT119,R15,FY26-Q3,1995000
QT120,R15,FY26-Q4,1785000
*
Üâ’Ÿ c5bdb68682a74fab911d657f28a93e27
≈
data/reps.csvárep_id,rep_name,territory,region,hire_date
R01,Avery Colton,Boston,Northeast,2023-08-19
R02,Jordan Pell,New York,Northeast,2023-07-21
R03,Morgan Vance,Philadelphia,Northeast,2022-03-02
R04,Riley Stroud,Atlanta,Southeast,2017-04-24
R05,Casey Lindqvist,Florida,Southeast,2023-01-14
R06,Taylor Okafor,Carolinas-Tennessee,Southeast,2022-02-22
R07,Quinn Harrow,Chicago,Midwest,2016-06-23
R08,Devon Marsh,Ohio Valley,Midwest,2017-05-08
R09,Skyler Ames,Upper Midwest,Midwest,2021-04-27
R10,Reese Dalton,Dallas,Southwest,2019-06-14
R11,Cameron Ito,Houston,Southwest,2020-07-14
R12,Harper Novak,Desert,Southwest,2023-10-22
R13,Emerson Reyes,Northern California,West,2021-08-10
R14,Rowan Blythe,Southern California,West,2023-06-06
R15,Parker Sandoval,Pacific Northwest,West,2022-02-24
*
Üâ’Ÿ 4ed2c17ca3370720eea23c2354e329ab
≈î
data/surgeons.csvÇîsurgeon_id,surgeon_name,specialty,account_id,annual_implant_procedures
D001,Dr. Lane Abara,Joint Replacement,A001,196
D002,Dr. Noel Lindgren,Joint Replacement,A002,489
D003,Dr. Kendall Corwin,Joint Replacement,A002,408
D004,Dr. Tatum Varga,Upper Extremity,A002,217
D005,Dr. Cameron Eskander,Orthopedic Trauma,A002,245
D006,Dr. Noel Sorrell,Joint Replacement,A003,252
D007,Dr. Jamie Corwin,Orthopedic Trauma,A003,118
D008,Dr. Hayden Nakada,Joint Replacement,A004,281
D009,Dr. Noel Zeller,Orthopedic Trauma,A004,132
D010,Dr. Alex Kestner,Joint Replacement,A005,228
D011,Dr. Ellis Dunmore,Orthopedic Trauma,A005,108
D012,Dr. Blair Underhay,Joint Replacement,A006,500
D013,Dr. Dana Lindgren,Joint Replacement,A006,416
D014,Dr. Ellis Bexley,Upper Extremity,A006,222
D015,Dr. Ellis Lindgren,Orthopedic Trauma,A006,250
D016,Dr. Marlow Lindgren,Joint Replacement,A007,329
D017,Dr. Hayden Eskander,Upper Extremity,A007,155
D018,Dr. Robin Farrow,Joint Replacement,A008,320
D019,Dr. Jamie Zeller,Joint Replacement,A008,259
D020,Dr. Finley Varga,Upper Extremity,A008,183
D021,Dr. Cameron Nakada,Joint Replacement,A009,361
D022,Dr. Hayden Ostrander,Upper Extremity,A009,170
D023,Dr. Kendall Abara,Joint Replacement,A010,287
D024,Dr. Peyton Kestner,Joint Replacement,A010,232
D025,Dr. Logan Tamsin,Upper Extremity,A010,164
D026,Dr. Blair Moreau,Joint Replacement,A011,463
D027,Dr. Robin Wexler,Joint Replacement,A011,386
D028,Dr. Jesse Gallant,Upper Extremity,A011,206
D029,Dr. Jamie Gallant,Orthopedic Trauma,A011,231
D030,Dr. Drew Quist,Joint Replacement,A012,517
D031,Dr. Blair Wexler,Joint Replacement,A012,431
D032,Dr. Sage Quist,Upper Extremity,A012,230
D033,Dr. Sage Abara,Orthopedic Trauma,A012,259
D034,Dr. Alex Tamsin,Joint Replacement,A013,352
D035,Dr. Blair Rennick,Joint Replacement,A013,285
D036,Dr. Cameron Sorrell,Upper Extremity,A013,201
D037,Dr. Peyton Zeller,Joint Replacement,A014,522
D038,Dr. Jesse Farrow,Joint Replacement,A014,435
D039,Dr. Peyton Imanov,Upper Extremity,A014,232
D040,Dr. Jamie Imanov,Orthopedic Trauma,A014,261
D041,Dr. Ellis Rennick,Joint Replacement,A015,219
D042,Dr. Jesse Tamsin,Orthopedic Trauma,A015,103
D043,Dr. Alex Bexley,Joint Replacement,A016,337
D044,Dr. Dana Nakada,Upper Extremity,A016,159
D045,Dr. Shawn Imanov,Joint Replacement,A017,255
D046,Dr. Logan Kestner,Joint Replacement,A017,206
D047,Dr. Noel Varga,Upper Extremity,A017,146
D048,Dr. Jesse Ostrander,Joint Replacement,A018,323
D049,Dr. Logan Gallant,Joint Replacement,A018,261
D050,Dr. Logan Moreau,Upper Extremity,A018,184
D051,Dr. Lane Yarrow,Joint Replacement,A019,333
D052,Dr. Logan Zeller,Upper Extremity,A019,156
D053,Dr. Shawn Quist,Joint Replacement,A020,336
D054,Dr. Blair Sorrell,Joint Replacement,A020,280
D055,Dr. Cameron Gallant,Upper Extremity,A020,149
D056,Dr. Kendall Sorrell,Orthopedic Trauma,A020,168
D057,Dr. Logan Dunmore,Joint Replacement,A021,378
D058,Dr. Cameron Abara,Joint Replacement,A021,315
D059,Dr. Ellis Imanov,Upper Extremity,A021,168
D060,Dr. Lane Zeller,Orthopedic Trauma,A021,189
D061,Dr. Alex Imanov,Joint Replacement,A022,511
D062,Dr. Jamie Sorrell,Joint Replacement,A022,426
D063,Dr. Noel Imanov,Upper Extremity,A022,227
D064,Dr. Finley Yarrow,Orthopedic Trauma,A022,255
D065,Dr. Ellis Yarrow,Joint Replacement,A023,360
D066,Dr. Marlow Bexley,Upper Extremity,A023,169
D067,Dr. Shawn Lindgren,Joint Replacement,A024,334
D068,Dr. Logan Varga,Joint Replacement,A024,278
D069,Dr. Robin Dunmore,Upper Extremity,A024,148
D070,Dr. Noel Dunmore,Orthopedic Trauma,A024,167
D071,Dr. Alex Corwin,Joint Replacement,A025,328
D072,Dr. Lane Kestner,Joint Replacement,A025,266
D073,Dr. Alex Hollis,Upper Extremity,A025,187
D074,Dr. Hayden Rennick,Joint Replacement,A026,267
D075,Dr. Robin Gallant,Orthopedic Trauma,A026,125
D076,Dr. Alex Varga,Joint Replacement,A027,398
D077,Dr. Lane Sorrell,Orthopedic Trauma,A027,188
D078,Dr. Finley Kestner,Joint Replacement,A028,208
D079,Dr. Jesse Quist,Orthopedic Trauma,A028,98
D080,Dr. Jamie Farrow,Joint Replacement,A029,339
D081,Dr. Peyton Farrow,Joint Replacement,A029,274
D082,Dr. Noel Moreau,Upper Extremity,A029,193
D083,Dr. Finley Eskander,Joint Replacement,A030,357
D084,Dr. Kendall Nakada,Joint Replacement,A030,289
D085,Dr. Dana Varga,Upper Extremity,A030,204
D086,Dr. Jamie Dunmore,Joint Replacement,A031,302
D087,Dr. Tatum Lindgren,Joint Replacement,A031,245
D088,Dr. Lane Hollis,Upper Extremity,A031,173
D089,Dr. Shawn Sorrell,Joint Replacement,A032,451
D090,Dr. Marlow Quist,Joint Replacement,A032,376
D091,Dr. Peyton Moreau,Upper Extremity,A032,200
D092,Dr. Logan Wexler,Orthopedic Trauma,A032,225
D093,Dr. Finley Dunmore,Joint Replacement,A033,380
D094,Dr. Alex Nakada,Upper Extremity,A033,179
D095,Dr. Finley Zeller,Joint Replacement,A034,536
D096,Dr. Marlow Corwin,Joint Replacement,A034,446
D097,Dr. Robin Lindgren,Upper Extremity,A034,238
D098,Dr. Drew Kestner,Orthopedic Trauma,A034,268
D099,Dr. Noel Underhay,Joint Replacement,A035,332
D100,Dr. Peyton Tamsin,Joint Replacement,A035,269
D101,Dr. Alex Wexler,Upper Extremity,A035,190
D102,Dr. Blair Yarrow,Joint Replacement,A036,239
D103,Dr. Shawn Rennick,Upper Extremity,A036,112
D104,Dr. Marlow Moreau,Joint Replacement,A037,249
D105,Dr. Hayden Hollis,Joint Replacement,A038,370
D106,Dr. Alex Dunmore,Joint Replacement,A038,308
D107,Dr. Drew Abara,Upper Extremity,A038,164
D108,Dr. Alex Abara,Orthopedic Trauma,A038,185
D109,Dr. Finley Gallant,Joint Replacement,A039,326
D110,Dr. Finley Moreau,Joint Replacement,A039,272
D111,Dr. Lane Tamsin,Upper Extremity,A039,145
D112,Dr. Alex Sorrell,Orthopedic Trauma,A039,163
D113,Dr. Hayden Farrow,Joint Replacement,A040,301
D114,Dr. Shawn Bexley,Upper Extremity,A040,142
D115,Dr. Shawn Hollis,Joint Replacement,A041,342
D116,Dr. Shawn Corwin,Upper Extremity,A041,161
D117,Dr. Jesse Rennick,Joint Replacement,A042,267
D118,Dr. Hayden Gallant,Joint Replacement,A043,315
D119,Dr. Ellis Farrow,Joint Replacement,A043,255
D120,Dr. Finley Abara,Upper Extremity,A043,180
D121,Dr. Peyton Abara,Joint Replacement,A044,289
D122,Dr. Hayden Wexler,Joint Replacement,A044,234
D123,Dr. Sage Gallant,Upper Extremity,A044,165
D124,Dr. Logan Jarrow,Joint Replacement,A045,338
D125,Dr. Tatum Wexler,Joint Replacement,A045,282
D126,Dr. Hayden Underhay,Upper Extremity,A045,150
D127,Dr. Alex Yarrow,Orthopedic Trauma,A045,169
D128,Dr. Hayden Quist,Joint Replacement,A046,242
D129,Dr. Jamie Yarrow,Upper Extremity,A046,114
D130,Dr. Drew Yarrow,Joint Replacement,A047,500
D131,Dr. Ellis Quist,Joint Replacement,A047,417
D132,Dr. Kendall Wexler,Upper Extremity,A047,222
D133,Dr. Peyton Eskander,Orthopedic Trauma,A047,250
D134,Dr. Noel Nakada,Joint Replacement,A048,313
D135,Dr. Finley Imanov,Joint Replacement,A048,254
D136,Dr. Jamie Bexley,Upper Extremity,A048,179
D137,Dr. Drew Dunmore,Joint Replacement,A049,374
D138,Dr. Jesse Nakada,Joint Replacement,A049,312
D139,Dr. Blair Imanov,Upper Extremity,A049,166
D140,Dr. Sage Imanov,Orthopedic Trauma,A049,187
D141,Dr. Shawn Tamsin,Joint Replacement,A050,380
D142,Dr. Robin Varga,Joint Replacement,A050,317
D143,Dr. Peyton Corwin,Upper Extremity,A050,169
D144,Dr. Shawn Eskander,Orthopedic Trauma,A050,190
D145,Dr. Drew Rennick,Joint Replacement,A051,328
D146,Dr. Hayden Zeller,Orthopedic Trauma,A051,155
D147,Dr. Sage Eskander,Joint Replacement,A052,479
D148,Dr. Ellis Zeller,Joint Replacement,A052,399
D149,Dr. Jamie Underhay,Upper Extremity,A052,213
D150,Dr. Lane Corwin,Orthopedic Trauma,A052,240
D151,Dr. Jamie Moreau,Joint Replacement,A053,330
D152,Dr. Dana Bexley,Orthopedic Trauma,A053,156
D153,Dr. Alex Lindgren,Joint Replacement,A054,358
D154,Dr. Robin Yarrow,Joint Replacement,A054,290
D155,Dr. Peyton Jarrow,Upper Extremity,A054,205
D156,Dr. Noel Hollis,Joint Replacement,A055,364
D157,Dr. Hayden Abara,Joint Replacement,A055,303
D158,Dr. Shawn Nakada,Upper Extremity,A055,162
D159,Dr. Robin Pellham,Orthopedic Trauma,A055,182
D160,Dr. Blair Zeller,Joint Replacement,A056,247
D161,Dr. Tatum Dunmore,Upper Extremity,A056,116
D162,Dr. Marlow Rennick,Joint Replacement,A057,499
D163,Dr. Hayden Bexley,Joint Replacement,A057,416
D164,Dr. Hayden Moreau,Upper Extremity,A057,222
D165,Dr. Drew Moreau,Orthopedic Trauma,A057,249
D166,Dr. Ellis Pellham,Joint Replacement,A058,269
D167,Dr. Finley Pellham,Upper Extremity,A058,126
D168,Dr. Dana Yarrow,Joint Replacement,A059,428
D169,Dr. Blair Eskander,Joint Replacement,A059,356
D170,Dr. Tatum Imanov,Upper Extremity,A059,190
D171,Dr. Blair Corwin,Orthopedic Trauma,A059,214
D172,Dr. Blair Varga,Joint Replacement,A060,339
D173,Dr. Shawn Jarrow,Upper Extremity,A060,160
D174,Dr. Jesse Yarrow,Joint Replacement,A061,338
D175,Dr. Shawn Dunmore,Joint Replacement,A061,282
D176,Dr. Jamie Kestner,Upper Extremity,A061,150
D177,Dr. Cameron Varga,Orthopedic Trauma,A061,169
D178,Dr. Logan Quist,Joint Replacement,A062,326
D179,Dr. Peyton Rennick,Upper Extremity,A062,153
D180,Dr. Shawn Yarrow,Joint Replacement,A063,594
D181,Dr. Noel Bexley,Joint Replacement,A063,495
D182,Dr. Drew Eskander,Upper Extremity,A063,264
D183,Dr. Finley Hollis,Orthopedic Trauma,A063,297
D184,Dr. Blair Bexley,Joint Replacement,A064,435
D185,Dr. Blair Tamsin,Joint Replacement,A064,362
D186,Dr. Marlow Underhay,Upper Extremity,A064,193
D187,Dr. Finley Rennick,Orthopedic Trauma,A064,217
D188,Dr. Jamie Quist,Joint Replacement,A065,367
D189,Dr. Peyton Dunmore,Upper Extremity,A065,172
D190,Dr. Robin Moreau,Joint Replacement,A066,219
D191,Dr. Logan Farrow,Orthopedic Trauma,A066,103
D192,Dr. Tatum Gallant,Joint Replacement,A067,277
D193,Dr. Kendall Pellham,Joint Replacement,A068,285
D194,Dr. Jesse Dunmore,Joint Replacement,A069,553
D195,Dr. Kendall Tamsin,Joint Replacement,A069,461
D196,Dr. Blair Abara,Upper Extremity,A069,246
D197,Dr. Alex Ostrander,Orthopedic Trauma,A069,277
D198,Dr. Peyton Underhay,Joint Replacement,A070,533
D199,Dr. Shawn Kestner,Joint Replacement,A070,444
D200,Dr. Logan Sorrell,Upper Extremity,A070,237
D201,Dr. Logan Bexley,Orthopedic Trauma,A070,266
D202,Dr. Drew Hollis,Joint Replacement,A071,234
D203,Dr. Lane Lindgren,Upper Extremity,A071,110
D204,Dr. Jamie Ostrander,Joint Replacement,A072,259
D205,Dr. Finley Tamsin,Orthopedic Trauma,A072,122
D206,Dr. Hayden Tamsin,Joint Replacement,A073,301
D207,Dr. Sage Dunmore,Upper Extremity,A073,142
D208,Dr. Drew Pellham,Joint Replacement,A074,258
D209,Dr. Drew Bexley,Upper Extremity,A074,121
D210,Dr. Marlow Nakada,Joint Replacement,A075,284
D211,Dr. Drew Wexler,Joint Replacement,A076,368
D212,Dr. Dana Jarrow,Joint Replacement,A076,298
D213,Dr. Tatum Underhay,Upper Extremity,A076,210
D214,Dr. Kendall Hollis,Joint Replacement,A077,346
D215,Dr. Dana Pellham,Joint Replacement,A077,288
D216,Dr. Marlow Hollis,Upper Extremity,A077,154
D217,Dr. Cameron Kestner,Orthopedic Trauma,A077,173
D218,Dr. Hayden Imanov,Joint Replacement,A078,372
D219,Dr. Cameron Jarrow,Joint Replacement,A078,310
D220,Dr. Dana Zeller,Upper Extremity,A078,165
D221,Dr. Noel Corwin,Orthopedic Trauma,A078,186
D222,Dr. Logan Imanov,Joint Replacement,A079,585
D223,Dr. Cameron Ostrander,Joint Replacement,A079,488
D224,Dr. Jamie Nakada,Upper Extremity,A079,260
D225,Dr. Drew Tamsin,Orthopedic Trauma,A079,293
D226,Dr. Dana Moreau,Joint Replacement,A080,301
D227,Dr. Tatum Eskander,Orthopedic Trauma,A080,141
D228,Dr. Dana Imanov,Joint Replacement,A081,372
D229,Dr. Peyton Ostrander,Joint Replacement,A081,310
D230,Dr. Dana Corwin,Upper Extremity,A081,165
D231,Dr. Drew Imanov,Orthopedic Trauma,A081,186
D232,Dr. Kendall Imanov,Joint Replacement,A082,248
D233,Dr. Noel Wexler,Orthopedic Trauma,A082,116
D234,Dr. Noel Abara,Joint Replacement,A083,438
D235,Dr. Marlow Abara,Joint Replacement,A083,365
D236,Dr. Shawn Farrow,Upper Extremity,A083,195
D237,Dr. Jesse Pellham,Orthopedic Trauma,A083,219
D238,Dr. Finley Ostrander,Joint Replacement,A084,295
D239,Dr. Robin Zeller,Joint Replacement,A084,239
D240,Dr. Finley Quist,Upper Extremity,A084,168
D241,Dr. Blair Quist,Joint Replacement,A085,299
D242,Dr. Kendall Eskander,Orthopedic Trauma,A085,140
D243,Dr. Alex Jarrow,Joint Replacement,A086,268
D244,Dr. Sage Rennick,Joint Replacement,A086,217
D245,Dr. Peyton Hollis,Upper Extremity,A086,153
D246,Dr. Ellis Abara,Joint Replacement,A087,343
D247,Dr. Sage Moreau,Orthopedic Trauma,A087,161
D248,Dr. Peyton Lindgren,Joint Replacement,A088,497
D249,Dr. Kendall Kestner,Joint Replacement,A088,414
D250,Dr. Dana Dunmore,Upper Extremity,A088,221
D251,Dr. Marlow Tamsin,Orthopedic Trauma,A088,249
D252,Dr. Kendall Quist,Joint Replacement,A089,371
D253,Dr. Robin Kestner,Joint Replacement,A089,301
D254,Dr. Hayden Kestner,Upper Extremity,A089,212
D255,Dr. Marlow Farrow,Joint Replacement,A090,328
D256,Dr. Hayden Pellham,Joint Replacement,A090,265
D257,Dr. Sage Sorrell,Upper Extremity,A090,187
D258,Dr. Cameron Tamsin,Joint Replacement,A091,423
D259,Dr. Blair Farrow,Joint Replacement,A091,352
D260,Dr. Finley Nakada,Upper Extremity,A091,188
D261,Dr. Robin Ostrander,Orthopedic Trauma,A091,211
D262,Dr. Tatum Abara,Joint Replacement,A092,505
D263,Dr. Ellis Eskander,Joint Replacement,A092,421
D264,Dr. Dana Abara,Upper Extremity,A092,224
D265,Dr. Kendall Gallant,Orthopedic Trauma,A092,252
D266,Dr. Alex Moreau,Joint Replacement,A093,468
D267,Dr. Blair Nakada,Joint Replacement,A093,390
D268,Dr. Jamie Jarrow,Upper Extremity,A093,208
D269,Dr. Finley Farrow,Orthopedic Trauma,A093,234
D270,Dr. Finley Sorrell,Joint Replacement,A094,484
D271,Dr. Ellis Corwin,Joint Replacement,A094,404
D272,Dr. Drew Corwin,Upper Extremity,A094,215
D273,Dr. Lane Quist,Orthopedic Trauma,A094,242
D274,Dr. Jesse Hollis,Joint Replacement,A095,488
D275,Dr. Tatum Hollis,Joint Replacement,A095,406
D276,Dr. Noel Quist,Upper Extremity,A095,217
D277,Dr. Hayden Dunmore,Orthopedic Trauma,A095,244
D278,Dr. Tatum Kestner,Joint Replacement,A096,372
D279,Dr. Finley Underhay,Joint Replacement,A096,310
D280,Dr. Blair Gallant,Upper Extremity,A096,165
D281,Dr. Kendall Zeller,Orthopedic Trauma,A096,186
D282,Dr. Dana Ostrander,Joint Replacement,A097,350
D283,Dr. Dana Sorrell,Joint Replacement,A097,283
D284,Dr. Jamie Pellham,Upper Extremity,A097,200
D285,Dr. Logan Rennick,Joint Replacement,A098,318
D286,Dr. Jesse Varga,Joint Replacement,A098,257
D287,Dr. Blair Pellham,Upper Extremity,A098,182
D288,Dr. Cameron Corwin,Joint Replacement,A099,347
D289,Dr. Sage Wexler,Joint Replacement,A099,281
D290,Dr. Dana Rennick,Upper Extremity,A099,198
D291,Dr. Blair Lindgren,Joint Replacement,A100,324
D292,Dr. Robin Abara,Joint Replacement,A100,262
D293,Dr. Blair Dunmore,Upper Extremity,A100,185
D294,Dr. Ellis Varga,Joint Replacement,A101,510
D295,Dr. Tatum Quist,Joint Replacement,A101,425
D296,Dr. Robin Underhay,Upper Extremity,A101,227
D297,Dr. Kendall Jarrow,Orthopedic Trauma,A101,255
D298,Dr. Drew Gallant,Joint Replacement,A102,334
D299,Dr. Drew Varga,Joint Replacement,A102,278
D300,Dr. Dana Farrow,Upper Extremity,A102,148
D301,Dr. Peyton Yarrow,Orthopedic Trauma,A102,167
D302,Dr. Kendall Rennick,Joint Replacement,A103,470
D303,Dr. Lane Rennick,Joint Replacement,A103,392
D304,Dr. Jamie Tamsin,Upper Extremity,A103,209
D305,Dr. Sage Pellham,Orthopedic Trauma,A103,235
D306,Dr. Logan Yarrow,Joint Replacement,A104,351
D307,Dr. Alex Eskander,Joint Replacement,A104,292
D308,Dr. Cameron Pellham,Upper Extremity,A104,156
D309,Dr. Finley Lindgren,Orthopedic Trauma,A104,175
D310,Dr. Sage Zeller,Joint Replacement,A105,540
D311,Dr. Noel Rennick,Joint Replacement,A105,450
D312,Dr. Noel Yarrow,Upper Extremity,A105,240
D313,Dr. Shawn Gallant,Orthopedic Trauma,A105,270
D314,Dr. Blair Hollis,Joint Replacement,A106,287
D315,Dr. Hayden Jarrow,Joint Replacement,A107,325
D316,Dr. Sage Lindgren,Orthopedic Trauma,A107,153
D317,Dr. Jamie Eskander,Joint Replacement,A108,324
D318,Dr. Blair Jarrow,Upper Extremity,A108,153
D319,Dr. Hayden Yarrow,Joint Replacement,A109,177
D320,Dr. Lane Dunmore,Joint Replacement,A110,226
D321,Dr. Ellis Tamsin,Upper Extremity,A110,106
D322,Dr. Noel Eskander,Joint Replacement,A111,252
D323,Dr. Ellis Nakada,Joint Replacement,A112,305
D324,Dr. Sage Kestner,Orthopedic Trauma,A112,144
D325,Dr. Robin Sorrell,Joint Replacement,A113,268
D326,Dr. Hayden Sorrell,Upper Extremity,A113,126
D327,Dr. Alex Quist,Joint Replacement,A114,232
D328,Dr. Robin Hollis,Orthopedic Trauma,A114,109
D329,Dr. Drew Nakada,Joint Replacement,A115,252
D330,Dr. Marlow Ostrander,Upper Extremity,A115,118
D331,Dr. Kendall Bexley,Joint Replacement,A116,203
D332,Dr. Dana Underhay,Joint Replacement,A117,291
D333,Dr. Marlow Imanov,Joint Replacement,A118,257
D334,Dr. Cameron Moreau,Joint Replacement,A119,260
D335,Dr. Drew Underhay,Orthopedic Trauma,A119,123
D336,Dr. Finley Bexley,Joint Replacement,A120,256
D337,Dr. Tatum Corwin,Joint Replacement,A121,174
D338,Dr. Marlow Sorrell,Joint Replacement,A122,280
D339,Dr. Marlow Varga,Orthopedic Trauma,A122,132
D340,Dr. Cameron Underhay,Joint Replacement,A123,295
D341,Dr. Tatum Bexley,Orthopedic Trauma,A123,139
D342,Dr. Ellis Hollis,Joint Replacement,A124,258
D343,Dr. Shawn Pellham,Upper Extremity,A124,121
D344,Dr. Drew Zeller,Joint Replacement,A125,277
D345,Dr. Blair Kestner,Joint Replacement,A126,177
D346,Dr. Robin Quist,Joint Replacement,A127,226
D347,Dr. Jamie Hollis,Orthopedic Trauma,A127,107
D348,Dr. Alex Zeller,Joint Replacement,A128,320
D349,Dr. Sage Underhay,Orthopedic Trauma,A128,150
D350,Dr. Drew Farrow,Joint Replacement,A129,298
D351,Dr. Noel Tamsin,Joint Replacement,A130,210
D352,Dr. Alex Rennick,Joint Replacement,A131,230
D353,Dr. Robin Corwin,Upper Extremity,A131,108
D354,Dr. Cameron Lindgren,Joint Replacement,A132,255
D355,Dr. Dana Wexler,Orthopedic Trauma,A132,120
D356,Dr. Lane Nakada,Joint Replacement,A133,272
D357,Dr. Kendall Dunmore,Joint Replacement,A134,253
D358,Dr. Cameron Quist,Upper Extremity,A134,119
D359,Dr. Ellis Ostrander,Joint Replacement,A135,311
D360,Dr. Finley Wexler,Upper Extremity,A135,146
D361,Dr. Kendall Yarrow,Joint Replacement,A136,269
D362,Dr. Peyton Bexley,Orthopedic Trauma,A136,127
D363,Dr. Logan Ostrander,Joint Replacement,A137,254
D364,Dr. Robin Tamsin,Upper Extremity,A137,120
D365,Dr. Tatum Nakada,Joint Replacement,A138,156
D366,Dr. Ellis Gallant,Joint Replacement,A139,207
D367,Dr. Jesse Corwin,Orthopedic Trauma,A139,98
D368,Dr. Lane Eskander,Joint Replacement,A140,198
D369,Dr. Lane Moreau,Joint Replacement,A141,347
D370,Dr. Tatum Yarrow,Orthopedic Trauma,A141,163
D371,Dr. Dana Eskander,Joint Replacement,A142,284
D372,Dr. Alex Underhay,Orthopedic Trauma,A142,133
D373,Dr. Lane Imanov,Joint Replacement,A143,339
D374,Dr. Noel Gallant,Upper Extremity,A143,160
D375,Dr. Peyton Sorrell,Joint Replacement,A144,234
D376,Dr. Marlow Dunmore,Joint Replacement,A145,279
D377,Dr. Sage Yarrow,Joint Replacement,A146,228
D378,Dr. Shawn Ostrander,Upper Extremity,A146,108
D379,Dr. Logan Abara,Joint Replacement,A147,330
D380,Dr. Alex Farrow,Orthopedic Trauma,A147,156
D381,Dr. Kendall Varga,Joint Replacement,A148,334
D382,Dr. Alex Pellham,Upper Extremity,A148,157
D383,Dr. Sage Hollis,Joint Replacement,A149,288
D384,Dr. Jamie Abara,Upper Extremity,A149,135
D385,Dr. Noel Farrow,Joint Replacement,A150,293
*
Üâ’Ÿ 76b50ae51e6c05bc03d99939515b0452
ﬂ
data/01_setup_and_load.sqlî-- I didn't use the code below, I added data through UI. 


-- -- STEP 1. Create the database and load the CSVs. ALL DATA IS SYNTHETIC.
-- -- Run in a Snowsight Workspace SQL file. Uses ACCOUNTADMIN: intended for your own trial account.
-- USE ROLE ACCOUNTADMIN;
-- CREATE WAREHOUSE IF NOT EXISTS DEMO_WH WAREHOUSE_SIZE = XSMALL AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = TRUE;
-- USE WAREHOUSE DEMO_WH;
-- CREATE DATABASE IF NOT EXISTS MEDDEVICE_DEMO;
-- CREATE SCHEMA IF NOT EXISTS MEDDEVICE_DEMO.COMMERCIAL;
-- USE SCHEMA MEDDEVICE_DEMO.COMMERCIAL;

-- CREATE OR REPLACE TABLE FISCAL_QUARTERS (FISCAL_QUARTER VARCHAR PRIMARY KEY, FISCAL_YEAR VARCHAR, QUARTER_NUMBER INT, QUARTER_START DATE, QUARTER_END DATE);
-- CREATE OR REPLACE TABLE PRODUCTS (PRODUCT_ID VARCHAR PRIMARY KEY, PRODUCT_NAME VARCHAR, PRODUCT_TYPE VARCHAR, PRODUCT_FAMILY VARCHAR, LIST_PRICE NUMBER(12,2), UNIT_COST NUMBER(12,2));
-- CREATE OR REPLACE TABLE REPS (REP_ID VARCHAR PRIMARY KEY, REP_NAME VARCHAR, TERRITORY VARCHAR, REGION VARCHAR, HIRE_DATE DATE);
-- CREATE OR REPLACE TABLE ACCOUNTS (ACCOUNT_ID VARCHAR PRIMARY KEY, ACCOUNT_NAME VARCHAR, ACCOUNT_TYPE VARCHAR, STATE VARCHAR, REP_ID VARCHAR, BED_COUNT INT, ANNUAL_IMPLANT_PROCEDURES INT, GPO VARCHAR);
-- CREATE OR REPLACE TABLE SURGEONS (SURGEON_ID VARCHAR PRIMARY KEY, SURGEON_NAME VARCHAR, SPECIALTY VARCHAR, ACCOUNT_ID VARCHAR, ANNUAL_IMPLANT_PROCEDURES INT);
-- CREATE OR REPLACE TABLE QUOTAS (QUOTA_ID VARCHAR PRIMARY KEY, REP_ID VARCHAR, FISCAL_QUARTER VARCHAR, QUOTA_AMOUNT NUMBER(14,2));
-- CREATE OR REPLACE TABLE SALES (SALES_LINE_ID VARCHAR PRIMARY KEY, ORDER_DATE DATE, FISCAL_QUARTER VARCHAR, ACCOUNT_ID VARCHAR, SURGEON_ID VARCHAR, REP_ID VARCHAR, PRODUCT_ID VARCHAR, UNITS INT, IMPLANT_PROCEDURES INT, LIST_PRICE NUMBER(12,2), NET_PRICE NUMBER(12,2), GROSS_REVENUE NUMBER(14,2), NET_REVENUE NUMBER(14,2), COGS NUMBER(14,2));
-- CREATE OR REPLACE TABLE OPPORTUNITIES (OPPORTUNITY_ID VARCHAR PRIMARY KEY, ACCOUNT_ID VARCHAR, REP_ID VARCHAR, PRODUCT_ID VARCHAR, CREATED_DATE DATE, EXPECTED_CLOSE_DATE DATE, STAGE VARCHAR, AMOUNT NUMBER(14,2), COMPETITOR VARCHAR, LOSS_REASON VARCHAR);

-- CREATE OR REPLACE FILE FORMAT CSV_FMT TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"' EMPTY_FIELD_AS_NULL = TRUE;
-- CREATE OR REPLACE STAGE LOAD_STAGE FILE_FORMAT = CSV_FMT;

-- -- >>> PAUSE HERE. In Snowsight, open MEDDEVICE_DEMO > COMMERCIAL > Stages > LOAD_STAGE
-- -- >>> and upload the 8 files from the data folder. Then run the rest.
-- LIST @LOAD_STAGE;   -- expect 8 files

-- COPY INTO FISCAL_QUARTERS FROM @LOAD_STAGE/fiscal_quarters.csv;
-- COPY INTO PRODUCTS        FROM @LOAD_STAGE/products.csv;
-- COPY INTO REPS            FROM @LOAD_STAGE/reps.csv;
-- COPY INTO ACCOUNTS        FROM @LOAD_STAGE/accounts.csv;
-- COPY INTO SURGEONS        FROM @LOAD_STAGE/surgeons.csv;
-- COPY INTO QUOTAS          FROM @LOAD_STAGE/quotas.csv;
-- COPY INTO SALES           FROM @LOAD_STAGE/sales.csv;
-- COPY INTO OPPORTUNITIES   FROM @LOAD_STAGE/opportunities.csv;

-- -- Expect: accounts 150, fiscal_quarters 8, opportunities 420, products 20, quotas 120, reps 15, sales 42518, surgeons 385
-- SELECT 'accounts' AS T, COUNT(*) AS N FROM ACCOUNTS UNION ALL SELECT 'fiscal_quarters', COUNT(*) FROM FISCAL_QUARTERS
-- UNION ALL SELECT 'opportunities', COUNT(*) FROM OPPORTUNITIES UNION ALL SELECT 'products', COUNT(*) FROM PRODUCTS
-- UNION ALL SELECT 'quotas', COUNT(*) FROM QUOTAS UNION ALL SELECT 'reps', COUNT(*) FROM REPS UNION ALL SELECT 'sales', COUNT(*) FROM SALES UNION ALL SELECT 'surgeons', COUNT(*) FROM SURGEONS
-- ORDER BY T;
*
¬Ï’Ÿ 2a0fc424c2fce53d584391c9e46a862f
º-
02_explore.sql˝,-- STEP 2. Exploration: go from "is the data sound?" to "what is happening and why?"
USE WAREHOUSE COMPUTE_WH;
USE SCHEMA BIOMETALL.COMMERCIAL;
USE ROLE ACCOUNTADMIN;

SHOW TABLES IN SCHEMA BIOMETALL.COMMERCIAL;

GRANT USAGE ON DATABASE BIOMETALL TO ROLE ACCOUNTADMIN;
GRANT USAGE ON SCHEMA BIOMETALL.COMMERCIAL TO ROLE ACCOUNTADMIN;
GRANT SELECT ON TABLE BIOMETALL.COMMERCIAL.SALES TO ROLE ACCOUNTADMIN;



-- Q1. Data quality: orphan keys and bad values (every count should be 0)
SELECT SUM(CASE WHEN a.ACCOUNT_ID IS NULL THEN 1 ELSE 0 END) AS ORPHAN_ACCOUNTS,
       SUM(CASE WHEN p.PRODUCT_ID IS NULL THEN 1 ELSE 0 END) AS ORPHAN_PRODUCTS,
       SUM(CASE WHEN s.NET_REVENUE <= 0 OR s.UNITS <= 0 THEN 1 ELSE 0 END) AS BAD_VALUES
FROM SALES s LEFT JOIN ACCOUNTS a ON a.ACCOUNT_ID = s.ACCOUNT_ID LEFT JOIN PRODUCTS p ON p.PRODUCT_ID = s.PRODUCT_ID;



-- Q2. The headline: revenue, margin and discount by fiscal year
SELECT q.FISCAL_YEAR, ROUND(SUM(s.NET_REVENUE)) AS NET_REVENUE,
       ROUND(100.0 * (1 - SUM(s.COGS) / SUM(s.NET_REVENUE)), 1) AS GROSS_MARGIN_PCT,
       ROUND(100.0 * (1 - SUM(s.NET_REVENUE) / SUM(s.GROSS_REVENUE)), 1) AS DISCOUNT_PCT
FROM SALES s JOIN FISCAL_QUARTERS q ON q.FISCAL_QUARTER = s.FISCAL_QUARTER
GROUP BY q.FISCAL_YEAR ORDER BY q.FISCAL_YEAR;

-- Q3. Quota attainment by region, FY26. Sum each side BEFORE joining, or quota gets multiplied by every sales line.
WITH S AS (SELECT REP_ID, SUM(NET_REVENUE) AS REV FROM SALES WHERE FISCAL_QUARTER LIKE 'FY26%' GROUP BY REP_ID),
     T AS (SELECT REP_ID, SUM(QUOTA_AMOUNT) AS QUOTA FROM QUOTAS WHERE FISCAL_QUARTER LIKE 'FY26%' GROUP BY REP_ID)
SELECT r.REGION, ROUND(SUM(S.REV)) AS NET_REVENUE, SUM(T.QUOTA) AS QUOTA, ROUND(100.0 * SUM(S.REV) / SUM(T.QUOTA), 1) AS ATTAINMENT_PCT
FROM SALES_REPS r JOIN S ON S.REP_ID = r.REP_ID JOIN T ON T.REP_ID = r.REP_ID
GROUP BY r.REGION ORDER BY ATTAINMENT_PCT;

-- Q4. Why is the Southeast short? Surgeons with 20+ of our implant procedures in FY25 and none in FY26-Q4.
-- Their hospitals may still be ordering, so an account-level "stopped buying" report misses this.
SELECT r.REGION, a.ACCOUNT_ID, a.ACCOUNT_NAME, g.SURGEON_ID, g.SURGEON_NAME, MAX(s.ORDER_DATE) AS LAST_ORDER,
       SUM(CASE WHEN s.FISCAL_QUARTER LIKE 'FY25%' THEN s.IMPLANT_PROCEDURES ELSE 0 END) AS FY25_PROCEDURES,
       ROUND(SUM(CASE WHEN s.FISCAL_QUARTER LIKE 'FY25%' THEN s.NET_REVENUE ELSE 0 END)) AS FY25_REVENUE
FROM SALES s JOIN SURGEONS g ON g.SURGEON_ID = s.SURGEON_ID JOIN ACCOUNTS a ON a.ACCOUNT_ID = g.ACCOUNT_ID JOIN SALES_REPS r ON r.REP_ID = a.REP_ID
GROUP BY r.REGION, a.ACCOUNT_ID, a.ACCOUNT_NAME, g.SURGEON_ID, g.SURGEON_NAME
HAVING SUM(CASE WHEN s.FISCAL_QUARTER = 'FY26-Q4' THEN 1 ELSE 0 END) = 0
   AND SUM(CASE WHEN s.FISCAL_QUARTER LIKE 'FY25%' THEN s.IMPLANT_PROCEDURES ELSE 0 END) >= 20
ORDER BY FY25_REVENUE DESC;

-- Q5. The hidden problem: West hits quota while implant discounting erodes margin.
-- Implants only: a single robot sale can swing a quarter's blended margin.
SELECT s.FISCAL_QUARTER, ROUND(SUM(s.NET_REVENUE)) AS NET_REVENUE,
       ROUND(100.0 * (1 - SUM(s.NET_REVENUE) / SUM(s.GROSS_REVENUE)), 1) AS DISCOUNT_PCT,
       ROUND(100.0 * (1 - SUM(s.COGS) / SUM(s.NET_REVENUE)), 1) AS GROSS_MARGIN_PCT
FROM SALES s JOIN SALES_REPS r ON r.REP_ID = s.REP_ID JOIN PRODUCTS p ON p.PRODUCT_ID = s.PRODUCT_ID
WHERE r.REGION = 'West' AND p.PRODUCT_TYPE = 'Implant'
GROUP BY s.FISCAL_QUARTER ORDER BY s.FISCAL_QUARTER;

-- Q6. White space: high-volume accounts (700+ implant procedures a year) with our lowest share of procedures, FY26
SELECT a.ACCOUNT_ID, a.ACCOUNT_NAME, r.REGION, a.ANNUAL_IMPLANT_PROCEDURES, SUM(s.IMPLANT_PROCEDURES) AS OUR_PROCEDURES,
       ROUND(100.0 * SUM(s.IMPLANT_PROCEDURES) / a.ANNUAL_IMPLANT_PROCEDURES, 1) AS PROCEDURE_SHARE_PCT
FROM ACCOUNTS a JOIN SALES_REPS r ON r.REP_ID = a.REP_ID JOIN SALES s ON s.ACCOUNT_ID = a.ACCOUNT_ID
WHERE a.ANNUAL_IMPLANT_PROCEDURES >= 700 AND s.FISCAL_QUARTER LIKE 'FY26%'
GROUP BY a.ACCOUNT_ID, a.ACCOUNT_NAME, r.REGION, a.ANNUAL_IMPLANT_PROCEDURES ORDER BY PROCEDURE_SHARE_PCT LIMIT 12;

-- Q7. Robotics pull-through: average quarterly implant procedures per account, by quarters since its first robot or navigation system
WITH FIRST_CAP AS (
  SELECT s.ACCOUNT_ID, MIN(q.QUARTER_NUMBER) AS CAP_Q FROM SALES s JOIN FISCAL_QUARTERS q ON q.FISCAL_QUARTER = s.FISCAL_QUARTER
  WHERE s.PRODUCT_ID IN ('CAP-100', 'CAP-200') GROUP BY s.ACCOUNT_ID),
IMP AS (
  SELECT s.ACCOUNT_ID, q.QUARTER_NUMBER, SUM(s.IMPLANT_PROCEDURES) AS PROCS FROM SALES s
  JOIN FISCAL_QUARTERS q ON q.FISCAL_QUARTER = s.FISCAL_QUARTER GROUP BY s.ACCOUNT_ID, q.QUARTER_NUMBER)
SELECT d.QUARTER_NUMBER - f.CAP_Q AS QUARTERS_SINCE_CAPITAL, COUNT(DISTINCT d.ACCOUNT_ID) AS ACCOUNTS, ROUND(AVG(1.0 * d.PROCS), 1) AS AVG_IMPLANT_PROCEDURES
FROM IMP d JOIN FIRST_CAP f ON f.ACCOUNT_ID = d.ACCOUNT_ID
WHERE f.CAP_Q BETWEEN 2 AND 5 AND d.QUARTER_NUMBER - f.CAP_Q BETWEEN -1 AND 3
GROUP BY d.QUARTER_NUMBER - f.CAP_Q ORDER BY QUARTERS_SINCE_CAPITAL;

-- Q8. Win rate by named competitor (count of won / count of closed)
SELECT COMPETITOR, COUNT(*) AS CLOSED_DEALS,
       ROUND(100.0 * SUM(CASE WHEN STAGE = 'Closed Won' THEN 1 ELSE 0 END) / COUNT(*), 1) AS WIN_RATE_PCT
FROM OPPORTUNITIES WHERE STAGE IN ('Closed Won', 'Closed Lost') GROUP BY COMPETITOR ORDER BY WIN_RATE_PCT;

-- Q9. Implant mix: which joints drive revenue
SELECT p.PRODUCT_FAMILY, ROUND(SUM(CASE WHEN s.FISCAL_QUARTER LIKE 'FY25%' THEN s.NET_REVENUE ELSE 0 END)) AS FY25_REVENUE,
       ROUND(SUM(CASE WHEN s.FISCAL_QUARTER LIKE 'FY26%' THEN s.NET_REVENUE ELSE 0 END)) AS FY26_REVENUE
FROM SALES s JOIN PRODUCTS p ON p.PRODUCT_ID = s.PRODUCT_ID WHERE p.PRODUCT_TYPE = 'Implant'
GROUP BY p.PRODUCT_FAMILY ORDER BY FY26_REVENUE DESC;
*
∫ë’Ÿ 2172b5507d8eba0eaf170b34b7ebb4b0
áJ
04_semantic_view_and_agent.sql∏I-- STEP 4. Teach Snowflake the business language, then put an agent on top.
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DEMO_WH;
USE SCHEMA MEDDEVICE_DEMO.COMMERCIAL;

-- Lets the agent reach models hosted outside your region. This is an ACCOUNT-WIDE setting:
-- fine in your own trial, but an admin/governance decision anywhere else.
ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';

-- 4A. SEMANTIC VIEW: the single governed definition of each metric
CREATE OR REPLACE SEMANTIC VIEW COMMERCIAL_SALES
  TABLES (
    quarters AS MEDDEVICE_DEMO.COMMERCIAL.FISCAL_QUARTERS PRIMARY KEY (FISCAL_QUARTER) COMMENT = 'Fiscal calendar. The fiscal year runs October to September.',
    products AS MEDDEVICE_DEMO.COMMERCIAL.PRODUCTS PRIMARY KEY (PRODUCT_ID) COMMENT = 'Orthopedic implants, surgical consumables and capital equipment',
    reps AS MEDDEVICE_DEMO.COMMERCIAL.REPS PRIMARY KEY (REP_ID) COMMENT = 'Sales reps, one per territory',
    accounts AS MEDDEVICE_DEMO.COMMERCIAL.ACCOUNTS PRIMARY KEY (ACCOUNT_ID) COMMENT = 'Hospitals, orthopedic specialty hospitals and ambulatory surgery centers',
    surgeons AS MEDDEVICE_DEMO.COMMERCIAL.SURGEONS PRIMARY KEY (SURGEON_ID) COMMENT = 'Surgeons who use our implants',
    sales AS MEDDEVICE_DEMO.COMMERCIAL.SALES PRIMARY KEY (SALES_LINE_ID) COMMENT = 'One row per product on an order',
    quotas AS MEDDEVICE_DEMO.COMMERCIAL.QUOTAS PRIMARY KEY (QUOTA_ID) COMMENT = 'One row per rep per fiscal quarter',
    opportunities AS MEDDEVICE_DEMO.COMMERCIAL.OPPORTUNITIES PRIMARY KEY (OPPORTUNITY_ID) COMMENT = 'Capital equipment pipeline'
  )
  RELATIONSHIPS (
    sales_to_quarters AS sales (FISCAL_QUARTER) REFERENCES quarters,
    sales_to_products AS sales (PRODUCT_ID) REFERENCES products,
    sales_to_reps AS sales (REP_ID) REFERENCES reps,
    sales_to_surgeons AS sales (SURGEON_ID) REFERENCES surgeons,
    sales_to_accounts AS sales (ACCOUNT_ID) REFERENCES accounts,
    quotas_to_reps AS quotas (REP_ID) REFERENCES reps,
    quotas_to_quarters AS quotas (FISCAL_QUARTER) REFERENCES quarters,
    opps_to_accounts AS opportunities (ACCOUNT_ID) REFERENCES accounts,
    opps_to_reps AS opportunities (REP_ID) REFERENCES reps,
    opps_to_products AS opportunities (PRODUCT_ID) REFERENCES products
  )
  FACTS (
    sales.line_units AS UNITS,
    sales.line_procedures AS IMPLANT_PROCEDURES,
    sales.line_gross AS GROSS_REVENUE,
    sales.line_net AS NET_REVENUE,
    sales.line_cogs AS COGS,
    quotas.quota_value AS QUOTA_AMOUNT,
    opportunities.opp_amount AS AMOUNT,
    accounts.procedures AS ANNUAL_IMPLANT_PROCEDURES
  )
  DIMENSIONS (
    quarters.fiscal_quarter AS FISCAL_QUARTER WITH SYNONYMS = ('quarter') COMMENT = 'Format FY26-Q1. FY26-Q1 is October to December 2025.',
    quarters.fiscal_year AS FISCAL_YEAR WITH SYNONYMS = ('year') COMMENT = 'FY25 or FY26',
    products.product_name AS PRODUCT_NAME,
    products.product_type AS PRODUCT_TYPE COMMENT = 'Implant, Consumable or Capital',
    products.product_family AS PRODUCT_FAMILY WITH SYNONYMS = ('product line', 'joint') COMMENT = 'Implant families are Knees, Hips, Shoulders and Trauma',
    reps.rep_name AS REP_NAME WITH SYNONYMS = ('salesperson', 'sales rep'),
    reps.territory AS TERRITORY,
    reps.region AS REGION COMMENT = 'Northeast, Southeast, Midwest, Southwest or West',
    surgeons.surgeon_id AS SURGEON_ID,
    surgeons.surgeon_name AS SURGEON_NAME WITH SYNONYMS = ('doctor', 'physician'),
    surgeons.specialty AS SPECIALTY,
    accounts.account_id AS ACCOUNT_ID,
    accounts.account_name AS ACCOUNT_NAME WITH SYNONYMS = ('customer', 'hospital name'),
    accounts.account_type AS ACCOUNT_TYPE COMMENT = 'Hospital, Orthopedic Specialty Hospital or ASC',
    accounts.state AS STATE,
    accounts.gpo AS GPO WITH SYNONYMS = ('buying group', 'group purchasing organization'),
    accounts.annual_procedure_volume AS ANNUAL_IMPLANT_PROCEDURES COMMENT = 'Estimated implant procedures per year. Use to filter for large accounts.',
    sales.order_date AS ORDER_DATE,
    opportunities.stage AS STAGE,
    opportunities.competitor AS COMPETITOR,
    opportunities.loss_reason AS LOSS_REASON,
    opportunities.expected_close_date AS EXPECTED_CLOSE_DATE
  )
  METRICS (
    sales.total_net_revenue AS SUM(sales.line_net) WITH SYNONYMS = ('sales', 'revenue') COMMENT = 'Revenue after discounts',
    sales.units_sold AS SUM(sales.line_units),
    sales.implant_procedure_count AS SUM(sales.line_procedures) WITH SYNONYMS = ('cases', 'procedures', 'implants') COMMENT = 'Procedures using our implants. One implant system equals one procedure.',
    sales.gross_margin_pct AS 100 * (1 - SUM(sales.line_cogs) / NULLIF(SUM(sales.line_net), 0)) WITH SYNONYMS = ('margin', 'GM') COMMENT = 'Percent of net revenue',
    sales.discount_pct AS 100 * (1 - SUM(sales.line_net) / NULLIF(SUM(sales.line_gross), 0)) WITH SYNONYMS = ('discount rate') COMMENT = 'Percent off list price',
    sales.last_order_date AS MAX(sales.order_date),
    quotas.quota AS SUM(quotas.quota_value) WITH SYNONYMS = ('target', 'plan'),
    accounts.total_procedures AS SUM(accounts.procedures),
    opportunities.pipeline_amount AS SUM(CASE WHEN opportunities.stage NOT IN ('Closed Won', 'Closed Lost') THEN opportunities.opp_amount END) WITH SYNONYMS = ('open pipeline'),
    opportunities.win_rate_pct AS 100 * COUNT_IF(opportunities.stage = 'Closed Won') / NULLIF(COUNT_IF(opportunities.stage IN ('Closed Won', 'Closed Lost')), 0) COMMENT = 'Won deals / closed deals, by count',
    procedure_share_pct AS 100 * sales.implant_procedure_count / NULLIF(accounts.total_procedures, 0) WITH SYNONYMS = ('market share', 'account share') COMMENT = 'Our implant procedures / all estimated annual implant procedures. Valid only by account and one full fiscal year.',
    quota_attainment_pct AS 100 * sales.total_net_revenue / NULLIF(quotas.quota, 0) WITH SYNONYMS = ('attainment', 'percent to plan')
  )
  COMMENT = 'Synthetic orthopedic implant commercial data, FY25 to FY26'
  AI_SQL_GENERATION 'The fiscal year runs October to September. Interpret quarter and year as fiscal unless the user says calendar. The latest complete quarter is FY26-Q4, ending 2026-09-30; treat it as last quarter. Quota exists only by rep and fiscal quarter: never split it by product, account or surgeon. Procedure share needs one full fiscal year because its denominator is annual; never calculate it by quarter, product or surgeon. Consumables and capital have no surgeon.';

-- 4B. Test it BEFORE building the agent. Compare to 02_explore.sql Q3: the numbers must match.
SELECT * FROM SEMANTIC_VIEW(
  COMMERCIAL_SALES
  DIMENSIONS reps.region
  METRICS sales.total_net_revenue, quotas.quota, quota_attainment_pct
  WHERE quarters.fiscal_year = 'FY26'
) ORDER BY quota_attainment_pct;

-- 4C. THE AGENT
CREATE OR REPLACE AGENT COMMERCIAL_ANALYST
  COMMENT = 'Answers sales and commercial questions in plain language'
  PROFILE = '{"display_name": "Commercial Sales Analyst"}'
  FROM SPECIFICATION
$$
models:
  orchestration: auto
instructions:
  response: >
    Lead with the answer in one sentence, then a small table. Always state the fiscal
    period and the metric definition used. Describe what the data shows and label any cause as a
    hypothesis. If the data cannot answer the question, say so and name what is missing.
  orchestration: >
    Use Sales_Data for every question about revenue, margin, discount, quota, accounts,
    surgeons, reps or pipeline. Never answer a numeric question without querying. If a term is
    ambiguous, ask one clarifying question. Decline questions about patients, clinical
    outcomes or product safety and direct the user to the appropriate department.
  sample_questions:
    - question: "Which region was furthest below quota in FY26?"
    - question: "How have implant discount and gross margin changed in the West by quarter?"
    - question: "Which accounts with 700 or more annual implant procedures have our lowest procedure share in FY26?"
    - question: "Which surgeons used our implants in FY25 but not in FY26-Q4?"
tools:
  - tool_spec:
      type: "cortex_analyst_text_to_sql"
      name: "Sales_Data"
      description: "Implant, consumable and capital net revenue, implant procedures, procedure share, surgeons, margin, discount, quota attainment, accounts and capital pipeline for FY25 and FY26"
tool_resources:
  Sales_Data:
    semantic_view: "MEDDEVICE_DEMO.COMMERCIAL.COMMERCIAL_SALES"
    execution_environment:
      type: "warehouse"
      warehouse: "DEMO_WH"
$$;

-- 4D. Give internal customers read-only access through their own role (replace YOUR_USERNAME)
CREATE ROLE IF NOT EXISTS COMMERCIAL_VIEWER;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_AGENT_USER TO ROLE COMMERCIAL_VIEWER;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_ANALYST_USER TO ROLE COMMERCIAL_VIEWER;
GRANT USAGE ON WAREHOUSE DEMO_WH TO ROLE COMMERCIAL_VIEWER;
GRANT USAGE ON DATABASE MEDDEVICE_DEMO TO ROLE COMMERCIAL_VIEWER;
GRANT USAGE ON SCHEMA MEDDEVICE_DEMO.COMMERCIAL TO ROLE COMMERCIAL_VIEWER;
GRANT SELECT ON ALL TABLES IN SCHEMA MEDDEVICE_DEMO.COMMERCIAL TO ROLE COMMERCIAL_VIEWER;
GRANT SELECT ON SEMANTIC VIEW COMMERCIAL_SALES TO ROLE COMMERCIAL_VIEWER;
GRANT USAGE ON AGENT COMMERCIAL_ANALYST TO ROLE COMMERCIAL_VIEWER;
-- GRANT ROLE COMMERCIAL_VIEWER TO USER YOUR_USERNAME;

-- Then open AI & ML > Agents > Commercial Sales Analyst and ask the questions in the README.
*
Üâ’Ÿ 9d798a36577306f87dc014558f586a34
ö
'exploration/008_sales_exploration.ipynb¬{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "c3b2f5e8-58cf-4c0f-82c3-7c4f02f9cd81",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Sales Exploration\n"
    },
    {
      "id": "c1301a80-6028-4536-9b12-de3918b9fa4c",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select *\nfrom biometall.commercial.sales",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "6192725f-56e3-4250-b9fa-02b36045de31",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
¬∆⁄Ÿ fc0a28f348a9230ad2c372b01ba2487f
í
*exploration/007_surgeons_exploration.ipynb∑{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "63a2a2cf-8290-4622-b0b2-a9373187e717",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Surgeon Exploration\n"
    },
    {
      "id": "9fb02db0-1ed9-4391-afde-a6478a1091a4",
      "cell_type": "code",
      "metadata": {
        "codeCollapsed": false,
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select * from biometall.commercial.surgeons"
    },
    {
      "id": "1c46a975-2680-4556-9df3-f32606f1d98f",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "select\n    surgeon_name,\n    surgeon_id,\n    count(*) OVER (\n        partition by surgeon_name\n        order by surgeon_name asc\n        ROWS BETWEEN unbounded preceding and current row\n    ) as surgeon_total\nfrom biometall.commercial.surgeons\n\norder by surgeon_name, surgeon_id\n",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "f1455229-50a4-406a-9060-290528baea86",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_3"
      },
      "source": "select surgeon_name, count(*) as surgeon_count\nfrom biometall.commercial.surgeons\ngroup by surgeon_name\norder by surgeon_count desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "a4f6f551-af30-480f-a3d4-ac06e5e5e831",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_4"
      },
      "source": "select\n    specialty,\n    sum(annual_implant_procedures) as total_procedures\nfrom biometall.commercial.surgeons\ngroup by specialty\norder by total_procedures desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "1bf0bbd7-5540-4567-bc30-9b3473988a12",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_5"
      },
      "source": "%%sql -r dataframe_5\nselect surgeon_name, annual_implant_procedures\nfrom biometall.commercial.surgeons\norder by annual_implant_procedures desc\nlimit 10",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "8bc7da5c-a40a-4097-bbc0-681d1b2bfc87",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_6"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
ã£÷Ÿ 556f7cdf9b5ce897a7a42fef059cfdaa
ß
&exploration/006_reps_exploration.ipynb–{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "4f51e2ef-50ef-4186-adcc-0c013d9174c4",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Reps Exploration"
    },
    {
      "id": "7dcc8da6-cdcf-4156-ad16-fe2a2c7eb873",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select * from biometall.commercial.sales_reps;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "3b6bec58-8ed6-4df8-9aac-28a7e5f893b6",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "select \n    region,\n    territory,\n    REP_ID,\n    count(*) as rep_count\nfrom biometall.commercial.sales_reps\ngroup by region, territory, REP_ID\norder by region, territory, rep_id desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "ed423635-15cb-4704-9f91-275475aa86ed",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_3"
      },
      "source": "select\n    rep_name,\n    hire_date,\n    round(datediff('day', hire_date,  current_date()) / 365.25, 2) as years_employed\nfrom biometall.commercial.sales_reps\norder by years_employed desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "f9b011aa-840c-4499-b20c-1968ce4ad57e",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_4"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
ûû÷Ÿ ceb304be5a3317b4e5d1fa03d897c4ec
‘
(exploration/005_quotas_exploration.ipynb˚{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "327afb64-d13b-46b0-b4e9-5fa72adc60fb",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Quota Exploration"
    },
    {
      "id": "846c3624-bb2c-4688-a349-c0766a5ae1b2",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select * from biometall.commercial.quotas;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "b92bec4e-0cef-4925-a8c7-24a50ecc7e4c",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_4"
      },
      "source": "select \n    REP_ID,\n    to_varchar(sum(quota_amount), '$999,999,990') as quota_sum\nfrom biometall.commercial.quotas\ngroup by REP_ID\norder by quota_sum desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "8c253ca7-36d4-4d6d-a309-b656d05860ca",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "select \n    REP_ID,\n    FISCAL_QUARTER,\n    to_varchar(quota_amount - lag(quota_amount) OVER (\n        PARTITION BY REP_ID\n        ORDER BY FISCAL_QUARTER\n    ), '$999,999,990') as quota_change\nfrom biometall.commercial.quotas\norder by REP_ID, FISCAL_QUARTER\n",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "fd8f052a-1c1e-4961-b9da-84c71ec27086",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_3"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
·ó÷Ÿ a99eeaa14f8c59d7622d3e693a2a6dce
€
exploration/004_products.ipynbå{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "b79f2e12-876c-4b5b-baaf-80d033e4271b",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Product Exploration"
    },
    {
      "id": "f4a9c63b-d4db-4129-b13c-0abf6b4e61ba",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select * from biometall.commercial.products",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "4d89ea05-aaa2-4629-9257-035d4c90d415",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "select \n    product_family,\n    to_varchar(sum(list_price), '$999,999,990') as list_price_sum,\n    to_varchar(sum(unit_cost), '$999,999,990') as unit_cost_sum,\n    to_varchar(sum(list_price) - sum(unit_cost), '$999,999,990') as margin\nfrom biometall.commercial.products\ngroup by product_family\norder by margin desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "d9b62c31-efe7-468c-8118-ed0381d404c7",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_3"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
—ê÷Ÿ c164af95a0e50c477e27e82dcd35bf14
ï
-exploration/003_opportunity_exploration.ipynb∑{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "79ba153b-ad70-43f0-9a8a-e8bb20e5475a",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Opportunities Exploration"
    },
    {
      "id": "8c36d2ac-2e2b-4ee0-bb54-cccfcd85a4c4",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select * from biometall.commercial.opportunities;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "fd7efd1e-09fd-4ac7-8f8f-aa7834365b35",
      "cell_type": "code",
      "metadata": {
        "language": "python"
      },
      "source": "df = dataframe_1\n\ndf.describe()",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "ab7ee92d-ef90-4987-8fbc-3d5a6222788f",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### Stage"
    },
    {
      "id": "ee2833f2-165c-4820-ba75-f01a1775b6a7",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_3"
      },
      "source": "select\n    stage,\n    count(*) as stage_count,\n    to_varchar(sum(amount), '$999,999,990') as stage_sum\nfrom \n    biometall.commercial.opportunities\ngroup by \n    stage",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "0bf624bc-2e4c-486f-ab57-1506e9d78bec",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### Competitor"
    },
    {
      "id": "2f98d163-cd0f-43fe-ad08-8c969639d97f",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_4"
      },
      "source": "%%sql -r dataframe_4\nselect\n    stage,\n    competitor,\n    count(*) as stage_count,\n    to_varchar(sum(amount), '$999,999,990') as stage_sum\nfrom \n    biometall.commercial.opportunities\ngroup by \n    stage, competitor\norder by \n    stage_sum desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "abee3b37-4a52-40b0-8e73-18454cb4aa51",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_5"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
êã÷Ÿ cf5efdbc438fea2c4ce31722f581d7c4
©
%exploration/002_fiscal_quarters.ipynb”{
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "ec9d9dee-a393-4ad1-b467-c658a5b78b67",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "# Fiscal Quarter Exploration"
    },
    {
      "id": "9ccf57db-ff6c-4b1a-b65c-1dd577168091",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "select * from biometall.commercial.fiscal_quarters;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "43924cea-9000-47b4-9131-d91b9197ad4c",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
ﬂä÷Ÿ 54f1a3529ce26beb8451d5599f5c145d
ß*
*exploration/001_accounts_exploration.ipynbÃ){
  "metadata": {
    "kernelspec": {
      "display_name": "Jupyter Notebook",
      "name": "jupyter"
    }
  },
  "nbformat_minor": 5,
  "nbformat": 4,
  "cells": [
    {
      "id": "6e550a12-4d14-4c9e-a14d-833440c44941",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "## Accounts Table"
    },
    {
      "id": "6d407172-8ea6-4569-888c-a5625ff18a42",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_1"
      },
      "source": "%%sql -r dataframe_1\nselect * from BIOMETALL.COMMERCIAL.ACCOUNTS;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "beefa9c7-72c7-48f5-865c-a336a1e38c6a",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### Account Types"
    },
    {
      "id": "b1e55b5e-a653-4e1a-802b-6b4f14255b7b",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_2"
      },
      "source": "%%sql -r dataframe_2\nselect \n    account_type,\n    count(*) \"account_count\",\nfrom   \n    biometall.commercial.accounts\ngroup by\n    account_type",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "38c42495-2250-425d-9d03-172dbd31acac",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### Accounts by State"
    },
    {
      "id": "eee3db8d-9814-4587-bfa8-295e92546360",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_4"
      },
      "source": "%%sql -r dataframe_4\nselect \n    state,\n    count(*) as state_count\nfrom \n    biometall.commercial.accounts\ngroup by \n    state\norder by \n    state_count desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "2c04b471-2db0-420a-a8b5-a8feb2ddd3fe",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### Accounts by Procedures and Bedcount"
    },
    {
      "id": "3ea7e980-9683-43d0-8dd9-7ea6f43871b2",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_3",
        "name": "beds_by_implants",
        "title": "beds_by_implants"
      },
      "source": "select \n    bed_count,\n    annual_implant_procedures,\n    account_type\nfrom \n    biometall.commercial.accounts",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "b6b75765-0f6b-4034-a35e-265b45bc5e68",
      "cell_type": "code",
      "metadata": {
        "language": "python"
      },
      "source": "import plotly.express as px\n\ndf = dataframe_3\n\nfig = px.scatter(\n    df, \n    x=\"BED_COUNT\", \n    y=\"ANNUAL_IMPLANT_PROCEDURES\",\n    color = \"ACCOUNT_TYPE\"\n)\nfig",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "a8120575-a085-43f5-a3cd-ebddbe45afc0",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### GPO"
    },
    {
      "id": "865c3d7d-798e-4579-be09-3ef8bef52790",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_5"
      },
      "source": "select gpo, count(*) as gpo_count\nfrom biometall.commercial.accounts\ngroup by gpo\norder by gpo_count desc;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "aa52fce4-e2f0-4431-ab30-bd6726a3be8a",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_6"
      },
      "source": "select * from biometall.commercial.accounts limit 5;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "1db1b957-3d20-40bd-a18e-906529fb52ed",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_9"
      },
      "source": "select\n    GPO,\n    sum(annual_implant_procedures) as procedures_count\nfrom \n    biometall.commercial.accounts\ngroup by\n    GPO",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "d0cac74d-b1b0-4364-a30c-f34e09521fd3",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true,
        "collapsed": false
      },
      "source": "### Reps"
    },
    {
      "id": "82b7e9f2-dc96-476b-bf86-c8808f112d4e",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_8"
      },
      "source": "select\n    rep_id,\n    count(*) as account_count,\n    sum(annual_implant_procedures) as procedure_count\nfrom \n    biometall.commercial.accounts  \ngroup by rep_id\norder by procedure_count desc",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "f3d69f79-6e14-4203-9188-26b616f86d16",
      "cell_type": "code",
      "metadata": {
        "language": "sql",
        "resultVariableName": "dataframe_7"
      },
      "source": "",
      "outputs": [],
      "execution_count": null
    }
  ]
}*
Õä÷Ÿ b1f2793a2441d38a3c9b0689e7747d97