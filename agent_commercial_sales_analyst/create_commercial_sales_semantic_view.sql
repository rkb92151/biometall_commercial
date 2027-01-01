-- Settings
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;
USE SCHEMA BIOMETALL.COMMERCIAL;



-- SEMANTIC VIEW: the single governed definition of each metric
CREATE OR REPLACE SEMANTIC VIEW COMMERCIAL_SALES
  TABLES (
    quarters AS BIOMETALL.COMMERCIAL.FISCAL_QUARTERS PRIMARY KEY (FISCAL_QUARTER) COMMENT = 'Fiscal calendar. The fiscal year runs October to September.',
    products AS BIOMETALL.COMMERCIAL.PRODUCTS PRIMARY KEY (PRODUCT_ID) COMMENT = 'Orthopedic implants, surgical consumables and capital equipment',
    reps AS BIOMETALL.COMMERCIAL.SALES_REPS PRIMARY KEY (REP_ID) COMMENT = 'Sales reps, one per territory',
    accounts AS BIOMETALL.COMMERCIAL.ACCOUNTS PRIMARY KEY (ACCOUNT_ID) COMMENT = 'Hospitals, orthopedic specialty hospitals and ambulatory surgery centers',
    surgeons AS BIOMETALL.COMMERCIAL.SURGEONS PRIMARY KEY (SURGEON_ID) COMMENT = 'Surgeons who use our implants',
    sales AS BIOMETALL.COMMERCIAL.SALES PRIMARY KEY (SALES_LINE_ID) COMMENT = 'One row per product on an order',
    quotas AS BIOMETALL.COMMERCIAL.QUOTAS PRIMARY KEY (QUOTA_ID) COMMENT = 'One row per rep per fiscal quarter',
    opportunities AS BIOMETALL.COMMERCIAL.OPPORTUNITIES PRIMARY KEY (OPPORTUNITY_ID) COMMENT = 'Capital equipment pipeline'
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
    reps.rep_name AS REP_NAME WITH SYNONYMS = ('salesperson', 'sales rep', 'rep'),
    reps.territory AS TERRITORY,
    reps.region AS REGION COMMENT = 'Northeast, Southeast, Midwest, Southwest or West',
    surgeons.surgeon_id AS SURGEON_ID,
    surgeons.surgeon_name AS SURGEON_NAME WITH SYNONYMS = ('doctor', 'physician','surgeon'),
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
