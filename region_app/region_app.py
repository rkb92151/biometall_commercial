# STEP 3. Streamlit in Snowflake dashboard. ALL DATA IS SYNTHETIC.
import altair as alt
import pandas as pd
import streamlit as st

st.set_page_config(page_title="Implant commercial performance", layout="wide")
conn = st.connection("snowflake")
DB = "BIOMETALL.COMMERCIAL"
BLUE, GRAY = "#257de0", "#b5b4ae"


@st.cache_data(ttl=600)
def load():
    # Sales and quota are each summed to region + quarter BEFORE joining, so quota is not double counted
    trend = conn.query(f"""
        WITH S AS (SELECT r.REGION, s.FISCAL_QUARTER, SUM(s.NET_REVENUE) AS NET,
                          SUM(CASE WHEN p.PRODUCT_TYPE = 'Implant' THEN s.NET_REVENUE ELSE 0 END) AS IMPLANT_NET,
                          SUM(CASE WHEN p.PRODUCT_TYPE = 'Implant' THEN s.GROSS_REVENUE ELSE 0 END) AS IMPLANT_GROSS,
                          SUM(CASE WHEN p.PRODUCT_TYPE = 'Implant' THEN s.COGS ELSE 0 END) AS IMPLANT_COGS
                   FROM {DB}.SALES s JOIN {DB}.PRODUCTS p ON p.PRODUCT_ID = s.PRODUCT_ID JOIN {DB}.SALES_REPS r ON r.REP_ID = s.REP_ID GROUP BY r.REGION, s.FISCAL_QUARTER),
             T AS (SELECT r.REGION, q.FISCAL_QUARTER, SUM(q.QUOTA_AMOUNT) AS QUOTA
                   FROM {DB}.QUOTAS q JOIN {DB}.SALES_REPS r ON r.REP_ID = q.REP_ID GROUP BY r.REGION, q.FISCAL_QUARTER)
        SELECT S.REGION, S.FISCAL_QUARTER, S.NET, S.IMPLANT_NET, S.IMPLANT_GROSS, S.IMPLANT_COGS, T.QUOTA
        FROM S JOIN T ON T.REGION = S.REGION AND T.FISCAL_QUARTER = S.FISCAL_QUARTER""")
    accounts = conn.query(f"""
        SELECT a.ACCOUNT_ID, a.ACCOUNT_NAME, r.REGION, a.ANNUAL_IMPLANT_PROCEDURES, SUM(s.IMPLANT_PROCEDURES) AS OUR_PROCEDURES
        FROM {DB}.ACCOUNTS a JOIN {DB}.SALES_REPS r ON r.REP_ID = a.REP_ID JOIN {DB}.SALES s ON s.ACCOUNT_ID = a.ACCOUNT_ID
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
