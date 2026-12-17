# analysis.R
# Project: info-agendas
# "Information and Agendas: Drivers of (In)Attention to Climate Change"
#
# Sourced by info-agendas.qmd. Builds the analysis objects the manuscript
# displays (tables/figures assembled in .qmd code chunks; some inline R).
#
# Part 1 -- Reproduce Nowlin (2019, Table 5.1): the OLS re-test of the
#   Liu, Lindquist & Vedlitz (2011) problem-stream model on congressional
#   climate-hearing counts, 1980-2016. This is the H1 baseline the paper
#   extends through 2024.
# Part 2 -- The extended DV series, 1969-2024.
# Part 3 -- All seven Table 5.1 variables extended to 1969-2024, and the
#   model re-estimated on the full series (m_extended), alongside the
#   original 1980-2016 reproduction (m_nowlin2019) for comparison.
# Part 4 -- Liu, Lindquist & Vedlitz (2011)'s own two-equation VAR approach
#   (not Nowlin's single-equation simplification), replicated and run on the
#   full 1969-2024 series. This is the model the manuscript's Results table
#   uses.
# Part 5 -- Figures: hearings per year, and the four problem indicators.
# Part 6 -- Agenda stages: the Part 4 congressional-attention equation
#   estimated on four DVs -- hearings, bills introduced, bills receiving a
#   committee vote, bills receiving a floor vote -- by Congress, 93rd-118th
#   (1973-2024); OLS, with negative binomial as a robustness check.
# Part 7 -- When party control starts to matter: REP x post-110th Congress
#   interaction models, recursive REP estimates by end year, and a sup-F
#   test for a break at an unknown date (bootstrap p-values).
# Part 8 -- Numbers cited inline in the manuscript text (txt).

library(dplyr)
library(modelsummary)
library(ggplot2)
library(patchwork)

# Significance markers for every model table: dagger for p < .10
table_stars <- c("\u2020" = .10, "*" = .05, "**" = .01, "***" = .001)

# --- Data ------------------------------------------------------------------
# gccData.csv: annual series behind Nowlin (2019) Ch. 5, 1980-2016.
#   hearings      count of congressional climate-change hearings (DV)
#   nyt           NYT climate articles that year
#   netPPM        year-over-year change in Mauna Loa CO2 (Net Keeling Level)
#   climateIndex  U.S. Climate Extremes Index (CEI)
#   eventCount    number of international focusing events that year
#   netArticles   year-over-year change in SCI/SSCI climate publications (NSP)
#   demCongress   Democratic control of the congressional chamber (0/1)
gcc <- read.csv("data/gccData.csv", strip.white = TRUE)
names(gcc) <- trimws(names(gcc))
gcc <- gcc[order(gcc$year), ]

# Nowlin (2019) follows Liu et al. (2011) in entering the problem-stream
# variables at a one-year lag, alongside a lagged dependent variable.
lag1 <- function(x) c(NA, head(x, -1))
gcc <- gcc |>
  mutate(
    hearings_lag    = lag1(hearings),
    nyt_lag         = lag1(nyt),
    netPPM_lag      = lag1(netPPM),
    climateIndex_lag = lag1(climateIndex),
    eventCount_lag  = lag1(eventCount),
    netArticles_lag = lag1(netArticles)
  )

# --- Nowlin (2019) Table 5.1 -------------------------------------------------
m_nowlin2019 <- lm(
  hearings ~ hearings_lag + nyt_lag + netPPM_lag + climateIndex_lag +
    eventCount_lag + netArticles_lag + demCongress,
  data = gcc
)

coef_map_n2019 <- c(
  "demCongress"      = "Democratic control of chamber",
  "nyt_lag"          = "NYT articles (t-1)",
  "netPPM_lag"       = "Net CO2 level (t-1)",
  "climateIndex_lag" = "Climate Extreme Index (t-1)",
  "eventCount_lag"   = "Focusing events (t-1)",
  "netArticles_lag"  = "Net scientific publications (t-1)",
  "hearings_lag"     = "Hearings (t-1)",
  "(Intercept)"      = "Constant"
)

tbl_nowlin2019_repro <- modelsummary(
  list("Climate hearings, 1980-2016" = m_nowlin2019),
  coef_map = coef_map_n2019,
  gof_map  = c("nobs", "r.squared", "adj.r.squared"),
  stars    = table_stars,
  title    = "Reproduction of Nowlin (2019), Table 5.1"
)

# --- Extended DV series, 1969-2024 ------------------------------------------
# dv_series_1969_2024.csv: the annual count of congressional climate hearings,
# spliced across four periods/instruments (full provenance, judgment calls,
# and caveats in data/hearings-2017-2022-methodology.md):
#   1969-1975  0 -- hand search of ProQuest Congressional (2026-09-23) found
#              no climate hearings in these years
#   1976-1979  gccHearings_deduped.csv (hand-coded) + 2 ProQuest-only
#              precedent/continuation judgment calls (memo Sec. 5a)
#   1980-2016  Nowlin (2019); same "hearings" column as gccData.csv above
#   2017-2022  GovInfo title+opening-statement content classifier, reconciled
#              against a manual-review worksheet and cross-checked against
#              ProQuest and congress.gov (memo Sec. 6a)
#   2023-2024  ProQuest title-only screen -- likely an undercount floor, no
#              opening-statement pass was available for these years (memo
#              Sec. 5, Sec. 7 item 7)
dv_series <- read.csv("data/dv_series_1969_2024.csv", strip.white = TRUE)
dv_series <- dv_series[order(dv_series$year), ]

# Sanity check: 1980-2016 in dv_series must reproduce gccData.csv$hearings
# exactly -- dv_series was built from that same source for this window, so
# any mismatch means one of the two files was edited out of sync.
chk <- merge(dv_series, gcc[, c("year", "hearings")], by = "year",
             suffixes = c("_dv", "_gcc"))
stopifnot(all(chk$hearings_dv == chk$hearings_gcc))

# --- Part 3: all seven IVs extended, 1969-2024 ------------------------------
# Provenance for each column (full detail + caveats in LOG.md and
# data/hearings-2017-2022-methodology.md):
#   netPPM, climateIndex  spliced -- original 1980-2016 values kept as-is;
#                         NOAA pulls fill 1969-1979 and 2017-2024 (negligible
#                         CO2 drift; CEI has real revision drift, spliced
#                         rather than refreshed for that reason)
#   nyt                   refreshed throughout 1969-2024 on today's NYT
#                         Article Search API -- a splice was rejected: the API
#                         returns ~1.4x-7x the original LexisNexis counts, a
#                         gap that grows over time, so the series now measures
#                         something closer to "content mentioning climate"
#   netArticles           Liu et al.'s NSP: the year-over-year change in the
#                         annual count of SCI-Expanded + SSCI climate
#                         publications. Spliced -- original 1980-2016 values
#                         kept as-is; 2017-2024 = today's WoS changes divided
#                         by 0.607 (mean new/original annual-count ratio,
#                         2007-2016; steady at 0.52-0.64 from 1994);
#                         1969-1979 = today's WoS changes, unscaled (-1..+2).
#                         Changes, not counts, are joined so the seam adds
#                         no artificial jump (splice_nsp.py in 03-data)
#   demCongress           1980-2016 unchanged; extension years use the
#                         reverse-engineered rule (unified Democratic control
#                         of both chambers -- verified against all 37
#                         original years with zero mismatches)
#   eventCount            1980-2016 unchanged; 2017-2024 from a criteria-
#                         screened re-application of Liu et al. (2011)'s own
#                         four-part IFE definition; 1969-1979 = 0 (no
#                         candidate event that early in either Liu's or
#                         Nowlin's list -- the earliest is the 1987 Montreal
#                         Protocol)
#   hearings              dv_series_1969_2024.csv (Part 2)
co2cei   <- read.csv("data/iv_co2_cei_1969_2024.csv", strip.white = TRUE)
nyt_iv   <- read.csv("data/iv_nyt_1969_2024.csv", strip.white = TRUE)
sci_iv   <- read.csv("data/iv_sciPublications_1969_2024.csv", strip.white = TRUE)
demc_ext <- read.csv("data/iv_demCongress_1969_1979_2017_2024.csv", strip.white = TRUE)
event_ext <- read.csv("data/iv_eventCount_2016_2024.csv", strip.white = TRUE)
event_ext <- event_ext[event_ext$year >= 2017, ]  # 2016 already covered by gcc

gccExt <- data.frame(year = 1969:2024)
gccExt <- merge(gccExt, dv_series[, c("year", "hearings")], by = "year", all.x = TRUE)
gccExt <- merge(gccExt, co2cei[, c("year", "netPPM_spliced", "climateIndex_spliced")],
                by = "year", all.x = TRUE)
gccExt <- merge(gccExt, nyt_iv[, c("year", "nyt")], by = "year", all.x = TRUE)
gccExt <- merge(gccExt, sci_iv[, c("year", "netArticles")], by = "year", all.x = TRUE)
names(gccExt)[names(gccExt) == "netPPM_spliced"] <- "netPPM"
names(gccExt)[names(gccExt) == "climateIndex_spliced"] <- "climateIndex"

gccExt$demCongress <- NA_real_
i <- match(gcc$year, gccExt$year)
gccExt$demCongress[i] <- gcc$demCongress
i <- match(demc_ext$year, gccExt$year)
gccExt$demCongress[i] <- demc_ext$demCongress

gccExt$eventCount <- NA_real_
i <- match(gcc$year, gccExt$year)
gccExt$eventCount[i] <- gcc$eventCount
i <- match(event_ext$year, gccExt$year)
gccExt$eventCount[i] <- event_ext$eventCount
gccExt$eventCount[gccExt$year %in% 1969:1979] <- 0

gccExt <- gccExt[order(gccExt$year), ]
stopifnot(!anyNA(gccExt))  # every column should be fully populated, 1969-2024
# Spliced series must keep the original 1980-2016 values exactly
i <- match(gcc$year, gccExt$year)
stopifnot(all(gccExt$netArticles[i] == gcc$netArticles),
          all(gccExt$netPPM[i] == gcc$netPPM))

gccExt <- gccExt |>
  mutate(
    hearings_lag     = lag1(hearings),
    nyt_lag          = lag1(nyt),
    netPPM_lag       = lag1(netPPM),
    climateIndex_lag = lag1(climateIndex),
    eventCount_lag   = lag1(eventCount),
    netArticles_lag  = lag1(netArticles)
  )

m_extended <- lm(
  hearings ~ hearings_lag + nyt_lag + netPPM_lag + climateIndex_lag +
    eventCount_lag + netArticles_lag + demCongress,
  data = gccExt
)

tbl_nowlin_comparison <- modelsummary(
  list("Original, 1980-2016" = m_nowlin2019, "Extended, 1969-2024" = m_extended),
  coef_map = coef_map_n2019,
  gof_map  = c("nobs", "r.squared", "adj.r.squared"),
  stars    = table_stars,
  title    = "Congressional Attention to Climate Change: Original vs. Extended Series"
)

# Tables shown in the manuscript (tbl_liu_var, tbl_liu_var_2005, tbl_stages)
# take no modelsummary title: the chunk's tbl-cap supplies the caption, and
# setting both prints the caption twice with two table numbers.

# --- Part 4: Liu, Lindquist & Vedlitz (2011)'s two-equation VAR -------------
# Liu et al. (2011) model media attention (MA, NYT climate articles) and
# congressional attention (CA, climate hearings) as a two-equation VAR(1)
# system, each equation OLS-estimated (p. 412-413):
#   MA_t = a1 + b1 MA_t-1 + b2 CA_t-1 + b3 REP_t + b4 NKL_t-1 + b5 CEI_t-1 +
#          b6 IFE_t + b7 IFE_t-1 + b8 NSP_t-1 + e1
#   CA_t = a2 + b9 CA_t-1 + b10 MA_t-1 + b11 REP_t + b12 NKL_t-1 +
#          b13 CEI_t-1 + b14 IFE_t + b15 IFE_t-1 + b16 NSP_t-1 + e2
# A reduced-form VAR with identical regressors on both sides is equivalent
# to estimating each equation separately by OLS -- exactly how Liu et al.
# report their Table 1, and how it's done here (two lm() calls).
#
# Three deliberate departures from Part 3's Nowlin-style single equation:
#   - CA (hearings) and MA (NYT articles) are modeled jointly, each a lagged
#     predictor of the other (the interagenda-spillover test)
#   - IFE is Liu's original 0/1 dummy (an international focusing event
#     occurred that year), not Nowlin's eventCount, entered at both t and
#     t-1 -- Liu's key finding is that media responds same-year, Congress
#     responds with a lag
#   - REP is Liu's 3-level Republican-control measure (1 = GOP controls
#     both chambers, -1 = Democrats control both, 0 = split control),
#     entered with no lag -- not Nowlin's binary demCongress
# Optimal lag = 1 throughout (matching both Liu's own lag-order-selection
# result, their note 16, and Nowlin's reduced form) except REP, which Liu
# also enter unlagged.
rep_iv <- read.csv("data/iv_REP_1969_2024.csv", strip.white = TRUE)

liu <- gccExt[, c("year", "hearings", "nyt", "netPPM", "climateIndex",
                   "eventCount", "netArticles")]
names(liu) <- c("year", "CA", "MA", "NKL", "CEI", "eventCount", "NSP")
liu$IFE <- as.integer(liu$eventCount > 0)  # Liu's dummy coding, not a count
liu <- merge(liu, rep_iv[, c("year", "REP")], by = "year")
liu <- liu[order(liu$year), ]
stopifnot(!anyNA(liu))

liu <- liu |>
  mutate(
    MA_lag  = lag1(MA),
    CA_lag  = lag1(CA),
    NKL_lag = lag1(NKL),
    CEI_lag = lag1(CEI),
    NSP_lag = lag1(NSP),
    IFE_lag = lag1(IFE)
  )

m_liu_media <- lm(
  MA ~ MA_lag + CA_lag + REP + NKL_lag + CEI_lag + IFE + IFE_lag + NSP_lag,
  data = liu
)
m_liu_congress <- lm(
  CA ~ CA_lag + MA_lag + REP + NKL_lag + CEI_lag + IFE + IFE_lag + NSP_lag,
  data = liu
)

coef_map_liu <- c(
  "MA_lag"      = "Media attention (t-1)",
  "CA_lag"      = "Congressional attention (t-1)",
  "REP"         = "Republican control",
  "NKL_lag"     = "Net Keeling level (t-1)",
  "CEI_lag"     = "Climate Extreme Index (t-1)",
  "IFE"         = "International focusing event (t)",
  "IFE_lag"     = "International focusing event (t-1)",
  "NSP_lag"     = "Net scientific publication (t-1)",
  "(Intercept)" = "Constant"
)

tbl_liu_var <- modelsummary(
  list("Media Attention" = m_liu_media, "Congressional Attention" = m_liu_congress),
  coef_map = coef_map_liu,
  gof_map  = c("nobs", "r.squared", "adj.r.squared"),
  stars    = table_stars
)

# --- Part 4b: same VAR, on Liu et al.'s original 1969-2005 window ----------
# Same two equations, same lag structure, same sample window as Liu et al.
# (2011): 1969-2005, n = 36 after the one-year lag (their Table 1 n).
liu2005 <- liu[liu$year <= 2005, ]

m_liu_media_2005 <- lm(
  MA ~ MA_lag + CA_lag + REP + NKL_lag + CEI_lag + IFE + IFE_lag + NSP_lag,
  data = liu2005
)
m_liu_congress_2005 <- lm(
  CA ~ CA_lag + MA_lag + REP + NKL_lag + CEI_lag + IFE + IFE_lag + NSP_lag,
  data = liu2005
)

tbl_liu_var_2005 <- modelsummary(
  list("Media Attention" = m_liu_media_2005, "Congressional Attention" = m_liu_congress_2005),
  coef_map = coef_map_liu,
  gof_map  = c("nobs", "r.squared", "adj.r.squared"),
  stars    = table_stars
)

# --- Part 5: Figures ---------------------------------------------------------
fig_hearings <- ggplot(dv_series, aes(x = year, y = hearings)) +
  geom_col(fill = "#2C5F7C") +
  labs(x = NULL, y = "Number of hearings") +
  theme_minimal(base_size = 12)

.indicator_theme <- theme_minimal(base_size = 11) +
  theme(plot.title = element_text(size = 11, face = "bold"))

fig_nyt <- ggplot(gccExt, aes(x = year, y = nyt)) +
  geom_line(linewidth = 0.8, color = "#D55E00") +
  labs(x = NULL, y = NULL, title = "NYT Articles") +
  .indicator_theme

fig_nsp <- ggplot(gccExt, aes(x = year, y = netArticles)) +
  geom_line(linewidth = 0.8, color = "#0072B2") +
  labs(x = NULL, y = NULL, title = "Net Scientific Publications") +
  .indicator_theme

fig_nkl <- ggplot(gccExt, aes(x = year, y = netPPM)) +
  geom_line(linewidth = 0.8, color = "#009E73") +
  labs(x = NULL, y = NULL, title = "Net CO2 Change (Keeling)") +
  .indicator_theme

fig_cei <- ggplot(gccExt, aes(x = year, y = climateIndex)) +
  geom_line(linewidth = 0.8, color = "#CC79A7") +
  labs(x = NULL, y = NULL, title = "Climate Extremes Index") +
  .indicator_theme

fig_indicators <- (fig_nyt + fig_nsp) / (fig_nkl + fig_cei)

# --- Part 6: Agenda stages -- hearings, introduction, committee, floor -------
# Four models of the congressional climate agenda, each with the right-hand
# side of Liu et al.'s congressional-attention equation (Part 4): own lag,
# media attention (t-1), REP, NKL (t-1), CEI (t-1), IFE (t), IFE (t-1),
# NSP (t-1). Only the dependent variable changes:
#   hearings     climate hearings (the Part 2 DV; CA in Part 4)
#   introduced   climate bills introduced in the period
#   committee    climate bills receiving a full-committee vote on reporting
#                that year ("Ordered to be reported", "Reported by ...", a
#                failed motion to report, or an original measure reported)
#   floor        climate bills receiving a floor decision in the House or
#                Senate that year (passage/failure, including voice votes and
#                suspensions; any recorded floor vote on the bill, incl.
#                cloture and recommit; any Voteview roll call linked to it)
# Each bill counts once per stage per year (a bill marked up by two
# committees in one year counts once); events are dated by the action date,
# not by the year the bill was introduced.
#
# Source: 03-data/climate-bills/ (outside this repo; project copies in
# data/climate-bills/, git-ignored). climate_bills.csv is the corpus;
# bill_events.csv (built by build_bill_events.py from the cached
# Congress.gov / GovInfo action histories) holds the dated events.
#
# Sample of bills. The corpus screens 1973-2002 bills by display title, but
# from 2003 on also admits bills found only by a climate subject tag (more
# than half of post-2003 bills, none before), which would put an artificial
# jump in the series in 2003. The main series therefore keeps bills with a
# core climate term in any title (climate, global warming, greenhouse,
# carbon tax / capture / dioxide, ...; README in 03-data), plus the corpus's
# hand-picked key climate laws whose titles do not name climate (EPAct 2005,
# ARRA, IIJA, IRA, ...), and drops House rules "providing for consideration".
# Restricting to the display title only would be closer still to the
# pre-2003 screen but drops ACES (H.R. 2454, 2009), whose climate term is in
# its official title only. bill_series_alt below builds both alternatives
# for robustness.
#
# Window: the bill corpus starts with the 93rd Congress (1973) and the IVs
# end in 2024, so all four models are estimated on the 94th-118th Congresses
# (n = 25 after the lag), hearings included, so the columns share a sample.
# The annual hearings model on its full 1970-2024 window is m_liu_congress
# (Part 4).
bills     <- read.csv("data/climate-bills/climate_bills.csv")
bill_flag <- read.csv("data/climate-bills/bill_sample_flags.csv")
bill_ev   <- read.csv("data/climate-bills/bill_events.csv")
bills <- merge(bills, bill_flag, by = "id")
stopifnot(nrow(bills) == nrow(bill_flag), is.logical(bills$display_title_core))

bills <- bills |>
  mutate(
    s_main    = (grepl("title_core", rule) | key_climate_law) & !procedural_rule,
    s_display = (display_title_core | key_climate_law) & !procedural_rule,
    s_all     = !procedural_rule & (!large_vehicle | key_climate_law)
  )

# --- 6a: unit of analysis = Congress ---------------------------------------
# The models are estimated on two-year Congresses, not calendar years. Bill
# introductions are heavily front-loaded into the first session of each
# Congress, so an annual series swings every other year (the annual
# introductions model has an own-lag coefficient of about -0.84); summing to
# the Congress removes that cycle. Bill events are assigned to a Congress by
# date (a Congress ends Jan 3 of odd years, so e.g. the Jan 1, 2021 NDAA veto
# override belongs to the 116th); the annual IVs and hearings by year. REP
# never changes within a Congress (checked below).
#
# Congress-level variables, from the annual series:
#   hearings, MA     summed (counts); MA then in 1,000s of articles
#   NKL, NSP         summed (annual net changes -> change over the Congress);
#                    NSP then in 1,000s of publications
#   (the rescaling keeps MA and NSP coefficients off 0.000 in the tables)
#   CEI              averaged (an index level)
#   IFE              1 if an international focusing event occurred in either
#                    year of the Congress
#   REP              constant within each Congress
# Lags are the previous Congress; IFE enters for the current and previous
# Congress, as in the annual model. Bill DVs count distinct bills per
# Congress (a bill reported in both sessions counts once).
# 93rd-118th Congress (1973-2024); n = 25 after the lag.
congress_of <- function(year) (year - 1789) %/% 2 + 1
congress_of_date <- function(date) {
  y <- as.integer(substr(date, 1, 4))
  congress_of(y) - (y %% 2 == 1 & substr(date, 6, 10) < "01-03")
}

# count of distinct bills reaching each stage, by year or by Congress
bill_series <- function(ids, unit = c("congress", "year")) {
  unit <- match.arg(unit)
  ev <- bill_ev[bill_ev$id %in% ids & bill_ev$year <= 2024, ]
  ev$period <- if (unit == "year") ev$year else congress_of_date(ev$date)
  ev <- ev |> distinct(id, event, period) |> count(period, event)
  periods <- if (unit == "year") 1973:2024 else congress_of(1973):congress_of(2024)
  out <- data.frame(period = periods)
  for (k in c("introduced", "committee_vote", "floor_vote")) {
    x <- ev[ev$event == k, ]
    v <- x$n[match(periods, x$period)]
    out[[k]] <- ifelse(is.na(v), 0L, v)
  }
  names(out) <- c(unit, "introduced", "committee", "floor")
  out
}

liu_cong <- liu |>
  mutate(congress = congress_of(year)) |>
  group_by(congress) |>
  summarise(first_year = min(year), n_years = n(),
            n_rep = n_distinct(REP), REP = first(REP),
            hearings = sum(CA), MA = sum(MA) / 1000, NKL = sum(NKL),
            CEI = mean(CEI), IFE = max(IFE), NSP = sum(NSP) / 1000,
            .groups = "drop") |>
  arrange(congress)
stopifnot(all(liu_cong$n_years == 2), all(liu_cong$n_rep == 1))
liu_cong <- liu_cong |>
  select(-n_years, -n_rep) |>
  mutate(MA_lag  = lag1(MA),  NKL_lag = lag1(NKL), CEI_lag = lag1(CEI),
         NSP_lag = lag1(NSP), IFE_lag = lag1(IFE))

stage_dvs <- c("hearings", "introduced", "committee", "floor")
add_dv_lags <- function(d) {
  for (k in intersect(stage_dvs, names(d))) d[[paste0(k, "_lag")]] <- lag1(d[[k]])
  d
}

stages <- merge(liu_cong, bill_series(bills$id[bills$s_main], "congress"),
                by = "congress")
stages <- add_dv_lags(stages[order(stages$congress), ])
stopifnot(min(stages$congress) == 93, max(stages$congress) == 118)

# Hearings are not a predictor in the bill models. Tried 2026-12-17: hearings
# (t-1) entered negative; same-Congress hearings entered strongly positive and
# absorbed the REP effect on bills, but a bootstrap mediation (REP ->
# hearings -> bills) was too unstable at n = 25 to support, so every model
# keeps the same right-hand side.
stage_rhs <- "MA_lag + REP + NKL_lag + CEI_lag + IFE + IFE_lag + NSP_lag"
fit_stage <- function(dv, data = stages) {
  lm(as.formula(paste(dv, "~", paste0(dv, "_lag"), "+", stage_rhs)), data = data)
}

# Robustness: negative binomial (MASS::glm.nb). All four DVs are
# overdispersed counts with many zeros at the committee and floor stages.
# The lagged DV enters as log(y[t-1] + 1), the usual form for a lagged count
# in a log-link model -- a raw lagged count makes the conditional mean
# explode in high-count periods.
fit_stage_nb <- function(dv, data = stages) {
  f <- as.formula(paste0(dv, " ~ log1p(", dv, "_lag) + ", stage_rhs))
  w <- character()
  m <- withCallingHandlers(MASS::glm.nb(f, data = data),
                           warning = function(cond) {
                             w <<- c(w, conditionMessage(cond))
                             invokeRestart("muffleWarning")
                           })
  attr(m, "fit_warnings") <- unique(w)
  m
}

stage_names <- c(hearings = "Hearings", introduced = "Introduced",
                 committee = "Committee", floor = "Floor")
# longer labels for the figure panels
stage_names_long <- c(hearings = "Hearings", introduced = "Bills introduced",
                      committee = "Committee votes", floor = "Floor votes")
stage_models    <- setNames(lapply(stage_dvs, fit_stage), stage_names)
stage_models_nb <- setNames(lapply(stage_dvs, fit_stage_nb), stage_names)

# Floor votes show almost no overdispersion (NB theta ~ 23, and glm.nb hits
# its alternation limit), so the NB is close to its Poisson limit: fit the
# Poisson directly, same specification. Overdispersion check: Pearson chi-square /
# residual df (~1 = Poisson-consistent).
m_stage_floor_pois <- glm(
  as.formula(paste("floor ~ log1p(floor_lag) +", stage_rhs)),
  family = poisson, data = stages
)
floor_pois_dispersion <- sum(residuals(m_stage_floor_pois, type = "pearson")^2) /
  df.residual(m_stage_floor_pois)

# one row for the own-lag term across the four columns
coef_map_stage <- c(
  setNames(rep("Dependent variable (t-1)", 4), paste0(stage_dvs, "_lag")),
  setNames(rep("log(Dependent variable (t-1) + 1)", 4),
           paste0("log1p(", stage_dvs, "_lag)")),
  coef_map_liu[names(coef_map_liu) != "CA_lag"]
)
# t indexes Congresses (stated in the table notes); short labels keep the
# five-column count-model table within the PDF page width
coef_map_stage["MA_lag"]  <- "Media attention, 1,000s (t-1)"
coef_map_stage["NSP_lag"] <- "Net sci. publications, 1,000s (t-1)"
coef_map_stage[grepl("^log1p", names(coef_map_stage))] <- "log(DV (t-1) + 1)"
coef_map_stage[grepl("_lag$", names(coef_map_stage)) &
                 coef_map_stage == "Dependent variable (t-1)"] <- "DV (t-1)"
stage_note <- "t indexes Congresses. DV = dependent variable."

# Main specification (manuscript): count models -- negative binomial for
# hearings, introductions, and committee votes; Poisson for floor votes,
# which show no significant overdispersion (LR test of NB vs Poisson,
# p = .40; NB theta ~23). Chosen over OLS (Session 9): the DVs are counts with
# variance far above the mean, OLS predicts negative counts for 1-3
# Congresses per DV and is heteroskedastic for hearings, and the log link
# gives proportional effects that are comparable across eras of very
# different activity levels. OLS versions go to the supplement
# (supplemental-materials.qmd) for comparability with Liu et al. (2011).
stage_models_count <- c(stage_models_nb[c("Hearings", "Introduced", "Committee")],
                        list("Floor" = m_stage_floor_pois))

tbl_stages <- modelsummary(
  stage_models_count,
  coef_map = coef_map_stage,
  gof_map  = c("nobs", "aic", "logLik"),
  stars    = table_stars,
  notes    = paste("Negative binomial; Floor is Poisson. Log-scale coefficients.",
                   stage_note)
)

# Supplement: OLS versions, and the floor-vote NB vs Poisson comparison
tbl_stages_ols <- modelsummary(
  stage_models,
  coef_map = coef_map_stage,
  gof_map  = c("nobs", "r.squared", "adj.r.squared"),
  stars    = table_stars,
  notes    = paste("OLS.", stage_note)
)

tbl_stages_floor <- modelsummary(
  list("Negative binomial" = stage_models_nb[["Floor"]],
       "Poisson" = m_stage_floor_pois),
  coef_map = coef_map_stage,
  gof_map  = c("nobs", "aic", "logLik"),
  stars    = table_stars,
  notes    = paste0("Floor votes. NB theta = ", round(stage_models_nb[["Floor"]]$theta, 1),
                    "; Poisson Pearson dispersion = ", round(floor_pois_dispersion, 2),
                    ". ", stage_note)
)

# Robustness: the same models on the two alternative bill samples
bill_series_alt <- list(
  display = bill_series(bills$id[bills$s_display], "congress"),
  all     = bill_series(bills$id[bills$s_all], "congress")
)
stage_models_alt <- lapply(bill_series_alt, function(bs) {
  d <- add_dv_lags(merge(liu_cong, bs, by = "congress"))
  list(ols = lapply(setNames(stage_dvs[-1], stage_dvs[-1]), fit_stage, data = d),
       nb  = lapply(setNames(stage_dvs[-1], stage_dvs[-1]), fit_stage_nb, data = d))
})

# For comparison: the same models on the annual series, 1974-2024 (n = 51)
stages_annual <- merge(liu, bill_series(bills$id[bills$s_main], "year"), by = "year")
names(stages_annual)[names(stages_annual) == "CA"] <- "hearings"
stages_annual <- add_dv_lags(stages_annual[order(stages_annual$year), ])
stopifnot(min(stages_annual$year) == 1973, !anyNA(stages_annual[, stage_dvs]))
stage_models_annual    <- setNames(lapply(stage_dvs, fit_stage, data = stages_annual),
                                   stage_names)
stage_models_annual_nb <- setNames(lapply(stage_dvs, fit_stage_nb, data = stages_annual),
                                   stage_names)

stages_long <- do.call(rbind, lapply(stage_dvs, function(k)
  data.frame(congress = stages$congress, stage = stage_names_long[[k]], n = stages[[k]])))
stages_long$stage <- factor(stages_long$stage, levels = stage_names_long)

fig_stages <- ggplot(stages_long, aes(x = congress, y = n)) +
  geom_col(fill = "#2C5F7C") +
  facet_wrap(~ stage, ncol = 2, scales = "free_y") +
  scale_x_continuous(breaks = seq(95, 115, by = 5)) +
  labs(x = "Congress", y = NULL) +
  .indicator_theme +
  theme(strip.text = element_text(size = 11, face = "bold"))

# --- Part 7: When does party control start to matter? ----------------------
# Exploratory checks (Session 9) found the REP effect is near zero before the
# 2006 election and strongly negative after it: in the annual Liu et al.
# congressional equation, REP stays insignificant for every 1969-T window
# through T = 2006 and turns significant once 2007 enters (the first year of
# the Democratic 110th Congress, when hearings jumped from 13 to 56).
#
# (a) Interaction models (count models in the manuscript, OLS in the
#     supplement): the Part 6 models by Congress plus post (= 1 from
#     the 110th Congress, 2007-08, on) and REP x post. REP is then the
#     effect before the 110th and REP + REP x post the effect after.
#     Caveats: the split was chosen after looking at the data, so the
#     interaction p-values are optimistic (a sup-F break test with Andrews
#     critical values would correct for that -- not done; needs strucchange);
#     and the post period has only ~4 changes in party control, with the
#     110th the most influential (dropping it leaves hearings and committee
#     votes significant, floor votes not).
# (b) Recursive estimates (OLS; supplement -- the count-model version is
#     unstable in the short early windows): the annual versions of the Part 6 models
#     (stages_annual, from 1974) re-estimated on 1974-T for each end year T,
#     tracking the REP coefficient and its 90% / 95% CIs.
break_congress <- 110

fit_break <- function(dv, data = stages, count = FALSE) {
  data$post <- as.integer(data$congress >= break_congress)
  if (count) {  # NB, except Poisson for floor votes (as in tbl_stages)
    f <- as.formula(paste0(dv, " ~ log1p(", dv, "_lag) + ", stage_rhs, " + post + REP:post"))
    if (dv == "floor") glm(f, family = poisson, data = data)
    else suppressWarnings(MASS::glm.nb(f, data = data))
  } else {
    f <- as.formula(paste(dv, "~", paste0(dv, "_lag"), "+", stage_rhs, "+ post + REP:post"))
    lm(f, data = data)
  }
}
break_models    <- setNames(lapply(stage_dvs, fit_break), stage_names)
break_models_nb <- setNames(lapply(stage_dvs, fit_break, count = TRUE), stage_names)

break_coef_map <- c("REP"      = "Republican control",
                    "post"     = "110th Congress on",
                    "REP:post" = "Republican control \u00d7 110th on")
break_note <- paste("All Table 1 controls included, not shown. Republican control =",
                    "effect before the 110th Congress (2007-08).")

tbl_break <- modelsummary(
  break_models_nb,
  coef_map = break_coef_map,
  gof_map  = c("nobs", "aic"),
  stars    = table_stars,
  notes    = paste("Negative binomial; Floor is Poisson.", break_note)
)

tbl_break_ols <- modelsummary(
  break_models,
  coef_map = break_coef_map,
  gof_map  = c("nobs", "r.squared"),
  stars    = table_stars,
  notes    = paste("OLS.", break_note)
)

# implied REP effect from the 110th Congress on (REP + REP x post), with SE
break_post_effect <- function(m) {
  b <- coef(m); V <- vcov(m)
  est <- b[["REP"]] + b[["REP:post"]]
  se  <- sqrt(V["REP", "REP"] + V["REP:post", "REP:post"] + 2 * V["REP", "REP:post"])
  c(est = est, se = se, p = 2 * pnorm(-abs(est / se)))
}

rep_recursive <- do.call(rbind, lapply(stage_dvs, function(dv) {
  do.call(rbind, lapply(1995:2024, function(T) {
    m  <- fit_stage(dv, stages_annual[stages_annual$year <= T, ])
    ct <- summary(m)$coefficients
    data.frame(stage = stage_names_long[[dv]], end_year = T, n = nobs(m),
               b = ct["REP", 1], se = ct["REP", 2], p = ct["REP", 4],
               df = df.residual(m))
  }))
}))
rep_recursive <- rep_recursive |>
  mutate(lo95 = b - qt(.975, df) * se, hi95 = b + qt(.975, df) * se,
         lo90 = b - qt(.95, df) * se,  hi90 = b + qt(.95, df) * se,
         stage = factor(stage, levels = stage_names_long))

fig_rep_recursive <- ggplot(rep_recursive, aes(x = end_year, y = b)) +
  geom_ribbon(aes(ymin = lo95, ymax = hi95), fill = "#2C5F7C", alpha = 0.12) +
  geom_ribbon(aes(ymin = lo90, ymax = hi90), fill = "#2C5F7C", alpha = 0.35) +
  geom_hline(yintercept = 0, linewidth = 0.4) +
  geom_vline(xintercept = 2007, linetype = "dashed", linewidth = 0.4) +
  geom_line(linewidth = 0.8, color = "#2C5F7C") +
  facet_wrap(~ stage, ncol = 2, scales = "free_y") +
  # darker band = 90% CI, lighter = 95% CI
  labs(x = "Last year in the estimation sample (sample starts 1974)",
       y = "Republican control coefficient") +
  .indicator_theme +
  theme(strip.text = element_text(size = 11, face = "bold"))


# (c) Formal break test: Andrews (1993) sup-F for a break at an unknown date
#     in the intercept and the REP coefficient (partial structural change,
#     q = 2; all other coefficients held constant). For each candidate break
#     (15% trimming at each end), F compares the Part 6 model with and
#     without post + REP x post; sup-F is the largest. The break date is the
#     argmax.
#     p-values: Hansen's (2000) fixed-regressor bootstrap (heteroskedastic
#     version: y* = null-model residuals x N(0,1), regressors -- including the
#     lagged DV -- held fixed), not Andrews' asymptotic critical values, which
#     are unreliable at n = 25. OLS only: the NB bootstrap was unstable at this
#     n (see Session 8 in LOG.md). Reported in the manuscript alongside the
#     count models, as the formal test of the break.
#     Estimated by Congress (main) and by year (stages_annual, n = 51, finer
#     break dates), each as a joint test and a slope-only test (below).
break_boot_reps <- 1999

# test = "joint": H0 no break; H1 break in intercept and REP (q = 2).
# test = "slope": a level shift at the candidate date is in both models; only
#   the change in the REP coefficient is tested (q = 1). This separates a
#   change in the party effect from a general rise in climate activity, which
#   alone can drive the joint test (e.g. the surge in bill introductions after
#   2018).
sup_f_test <- function(dv, data, time_var, test = c("joint", "slope"),
                       trim = 0.15, reps = break_boot_reps, seed = 20261217) {
  test <- match.arg(test)
  f0 <- as.formula(paste(dv, "~", paste0(dv, "_lag"), "+", stage_rhs))
  d  <- data[complete.cases(model.frame(f0, data, na.action = na.pass)), ]
  d  <- d[order(d[[time_var]]), ]
  X0 <- model.matrix(f0, d)
  y  <- d[[dv]]
  n  <- nrow(d); q <- if (test == "joint") 2 else 1
  times <- d[[time_var]]
  cand  <- times[seq(ceiling(trim * n) + 1, floor((1 - trim) * n))]

  qr0 <- qr(X0)
  e0  <- qr.resid(qr0, y)
  set.seed(seed)
  # bootstrap draws as columns; with fixed regressors only the errors matter
  Ystar <- e0 * matrix(rnorm(n * reps), n, reps)
  ssr0_obs  <- sum(e0^2)
  ssr0_boot <- colSums(qr.resid(qr0, Ystar)^2)

  fstats <- sapply(cand, function(tau) {
    post <- as.integer(times >= tau)
    X1   <- cbind(X0, post = post, rep_post = d$REP * post)
    qr1  <- qr(X1)
    if (qr1$rank < ncol(X1)) return(rep(NA_real_, reps + 1))
    if (test == "slope") {  # restricted model keeps the level shift
      qrr  <- qr(cbind(X0, post = post))
      ssr0_obs  <- sum(qr.resid(qrr, y)^2)
      ssr0_boot <- colSums(qr.resid(qrr, Ystar)^2)
    }
    ssr1  <- sum(qr.resid(qr1, y)^2)
    ssr1b <- colSums(qr.resid(qr1, Ystar)^2)
    df1 <- n - ncol(X1)
    c(((ssr0_obs - ssr1) / q) / (ssr1 / df1),
      ((ssr0_boot - ssr1b) / q) / (ssr1b / df1))
  })
  sup_obs  <- max(fstats[1, ], na.rm = TRUE)
  sup_boot <- apply(fstats[-1, , drop = FALSE], 1, max, na.rm = TRUE)
  list(dv = dv, sup_f = sup_obs, p = mean(sup_boot >= sup_obs),
       break_at = cand[which.max(fstats[1, ])],
       f_path = data.frame(time = cand, f = fstats[1, ]),
       n = n, candidates = range(cand))
}

break_tests <- list(
  congress_joint = setNames(lapply(stage_dvs, sup_f_test, data = stages,
                                   time_var = "congress", test = "joint"), stage_dvs),
  congress_slope = setNames(lapply(stage_dvs, sup_f_test, data = stages,
                                   time_var = "congress", test = "slope"), stage_dvs),
  annual_joint   = setNames(lapply(stage_dvs, sup_f_test, data = stages_annual,
                                   time_var = "year", test = "joint"), stage_dvs),
  annual_slope   = setNames(lapply(stage_dvs, sup_f_test, data = stages_annual,
                                   time_var = "year", test = "slope"), stage_dvs)
)

fmt_p <- function(p) if (p < .001) "<.001" else sub("^0", "", sprintf("%.3f", p))
fmt_break <- function(x, unit) {
  if (unit == "congress") paste0(x, "th (", 1789 + 2 * (x - 1), ")") else as.character(x)
}
break_test_results <- do.call(rbind, lapply(names(break_tests), function(k) {
  unit <- sub("_.*", "", k); test <- sub(".*_", "", k)
  do.call(rbind, lapply(stage_dvs, function(dv) {
    b <- break_tests[[k]][[dv]]
    data.frame(unit = unit, test = test, Outcome = unname(stage_names_long[dv]),
               Break = fmt_break(b$break_at, unit),
               `Sup-F` = sprintf("%.2f", b$sup_f), p = fmt_p(b$p),
               check.names = FALSE)
  }))
}))

# manuscript table: by Congress, joint and slope-only tests side by side
bt_j <- break_test_results[break_test_results$unit == "congress" & break_test_results$test == "joint", ]
bt_s <- break_test_results[break_test_results$unit == "congress" & break_test_results$test == "slope", ]
break_test_table <- data.frame(
  Outcome = bt_j$Outcome,
  `Break` = bt_j$Break, `Sup-F` = bt_j$`Sup-F`, p = bt_j$p,
  `Break ` = bt_s$Break, `Sup-F ` = bt_s$`Sup-F`, `p ` = bt_s$p,  # trailing spaces keep names unique
  check.names = FALSE)

tbl_break_test <- datasummary_df(
  break_test_table,
  notes = paste0("Andrews (1993) sup-F tests for a break at an unknown Congress, ",
                 "OLS, 15% trimming (candidates ",
                 break_tests$congress_joint[[1]]$candidates[1], "th-",
                 break_tests$congress_joint[[1]]$candidates[2],
                 "th). Right panel allows a level shift at the break date and ",
                 "tests Republican control only. p-values from Hansen's ",
                 "(2000) fixed-regressor bootstrap (", break_boot_reps, " draws).")
) |>
  tinytable::group_tt(j = list("Intercept and Republican control" = 2:4,
                               "Republican control only" = 5:7))

# --- Part 8: Numbers cited inline in the manuscript text -------------------
# Everything the text reports is computed here, so the prose updates when the
# data or models change. Effects of party control are reported for a move
# from unified Democratic (REP = -1) to unified Republican control (REP = 1),
# i.e. exp(2b) for the count models, as a percentage decrease.
fmt_p_txt <- function(p) {
  if (p < .001) "*p* < .001" else paste0("*p* = ", sub("^0", "", sprintf("%.3f", p)))
}
pct_drop <- function(b) round(100 * (1 - exp(2 * b)))
coef_txt <- function(m, term) {
  ct <- summary(m)$coefficients
  list(b = ct[term, 1], p = fmt_p_txt(ct[term, 4]), drop = pct_drop(ct[term, 1]),
       ratio = sprintf("%.2f", exp(ct[term, 1])))
}

main_bill_ids <- bills$id[bills$s_main & bills$year <= 2024]
main_ev <- bill_ev[bill_ev$id %in% main_bill_ids & bill_ev$year <= 2024, ]
est_rows <- stages[!is.na(stages$hearings_lag), ]  # the 25 Congresses estimated

overdispersion <- lapply(setNames(stage_dvs, stage_dvs), function(dv) {
  nb <- stage_models_nb[[stage_names[[dv]]]]
  po <- glm(formula(nb), family = poisson, data = stages)
  lr <- 2 * (as.numeric(logLik(nb)) - as.numeric(logLik(po)))
  list(mean = sprintf("%.1f", mean(est_rows[[dv]])),
       var  = format(round(var(est_rows[[dv]]), 1), big.mark = ","),
       theta = sprintf("%.1f", nb$theta),
       # LR test on the boundary of the parameter space: halve the chi2(1) p
       p = fmt_p_txt(0.5 * pchisq(lr, 1, lower.tail = FALSE)))
})

ols_neg <- sapply(stage_models, function(m) sum(fitted(m) < 0))

txt <- list(
  n_bills       = format(length(main_bill_ids), big.mark = ","),
  n_bills_all   = format(nrow(bills), big.mark = ","),
  n_committee   = length(unique(main_ev$id[main_ev$event == "committee_vote"])),
  n_floor       = length(unique(main_ev$id[main_ev$event == "floor_vote"])),
  n_congress    = nrow(est_rows),
  od            = overdispersion,
  ols_neg_min   = min(ols_neg), ols_neg_max = max(ols_neg),
  rep           = lapply(stage_models_count, coef_txt, term = "REP"),
  nkl_hear      = coef_txt(stage_models_count$Hearings, "NKL_lag"),
  nkl_comm      = coef_txt(stage_models_count$Committee, "NKL_lag"),
  ife_hear      = coef_txt(stage_models_count$Hearings, "IFE"),
  ife_lag_hear  = coef_txt(stage_models_count$Hearings, "IFE_lag"),
  brk_pre       = lapply(break_models_nb, coef_txt, term = "REP"),
  brk_post      = lapply(break_models_nb, function(m) {
    po <- break_post_effect(m)
    list(drop = pct_drop(po[["est"]]), p = fmt_p_txt(po[["p"]]))
  }),
  supf          = lapply(setNames(stage_dvs, stage_dvs), function(dv) {
    j <- break_tests$congress_joint[[dv]]; sl <- break_tests$congress_slope[[dv]]
    y <- 1789 + 2 * (sl$break_at - 1)
    list(break_at = paste0(sl$break_at, "th Congress (", y, "-", y + 1, ")"),
         p_joint = fmt_p_txt(j$p), p_slope = fmt_p_txt(sl$p))
  }),
  # annual version of the slope-only test (manuscript footnote): break year,
  # p, and the year of the largest F before 2010 (the earlier peak)
  supf_annual   = lapply(setNames(stage_dvs, stage_dvs), function(dv) {
    b  <- break_tests$annual_slope[[dv]]
    fp <- b$f_path[b$f_path$time < 2010, ]
    list(year = b$break_at, p = fmt_p_txt(b$p), early_peak = fp$time[which.max(fp$f)])
  })
)
txt$annual_break_years <- paste(sort(unique(sapply(txt$supf_annual, `[[`, "year"))),
                                collapse = " or ")
txt$annual_last_cand <- break_tests$annual_slope[[1]]$candidates[2]
txt$annual_n_after   <- max(stages_annual$year) - txt$annual_last_cand + 1
# spell out numbers under ten in the text
num_word <- function(n) {
  if (n < 10) c("zero", "one", "two", "three", "four", "five", "six", "seven",
                "eight", "nine")[n + 1] else as.character(n)
}
txt$annual_n_after <- num_word(txt$annual_n_after)

# --- Standalone check ------------------------------------------------------
if (sys.nframe() == 0) {
  cat("Nowlin (2019) Table 5.1 reproduction\n")
  cat("n =", length(m_nowlin2019$fitted.values),
      " (1980-2016, first year dropped by the lag)\n\n")
  print(round(summary(m_nowlin2019)$coefficients, 3))
  reported <- c(nyt_lag = 0.030, netPPM_lag = 3.743, climateIndex_lag = 0.236,
                eventCount_lag = 3.847, netArticles_lag = -0.001,
                demCongress = 11.085)
  got <- coef(m_nowlin2019)[names(reported)]
  cat("\nmax abs. difference from published coefficients:",
      formatC(max(abs(got - reported)), format = "e", digits = 2), "\n")

  cat("\nExtended DV series, 1969-2024 (n =", nrow(dv_series), "years)\n")
  print(dv_series)

  cat("\nExtended model, 1969-2024 (all seven IVs) -- m_extended\n")
  cat("n =", length(m_extended$fitted.values),
      " (1969-2024, first year dropped by the lag)\n\n")
  print(round(summary(m_extended)$coefficients, 3))
  cat("\nR-squared:", round(summary(m_extended)$r.squared, 3),
      " Adj. R-squared:", round(summary(m_extended)$adj.r.squared, 3), "\n")

  cat("\nLiu et al. (2011)-style VAR, 1969-2024 -- media attention (MA)\n")
  cat("n =", length(m_liu_media$fitted.values), "\n\n")
  print(round(summary(m_liu_media)$coefficients, 3))
  cat("\nLiu et al. (2011)-style VAR, 1969-2024 -- congressional attention (CA)\n")
  cat("n =", length(m_liu_congress$fitted.values), "\n\n")
  print(round(summary(m_liu_congress)$coefficients, 3))

  cat("\nLiu et al. (2011)-style VAR, 1969-2005 -- media attention (MA)\n")
  cat("n =", length(m_liu_media_2005$fitted.values), "\n\n")
  print(round(summary(m_liu_media_2005)$coefficients, 3))
  cat("\nLiu et al. (2011)-style VAR, 1969-2005 -- congressional attention (CA)\n")
  cat("n =", length(m_liu_congress_2005$fitted.values), "\n\n")
  print(round(summary(m_liu_congress_2005)$coefficients, 3))

  cat("\nAgenda-stage series by Congress, main bill sample (93rd-118th)\n")
  print(stages[, c("congress", "first_year", stage_dvs)], row.names = FALSE)
  coef_p <- function(m, term) {
    ct <- summary(m)$coefficients
    sprintf("%8.3f (%.3f)", ct[term, 1], ct[term, 4])
  }
  for (k in names(stage_models)) {
    cat("\nAgenda stage, OLS by Congress --", k, " n =", nobs(stage_models[[k]]), "\n")
    print(round(summary(stage_models[[k]])$coefficients, 3))
    m <- stage_models_nb[[k]]
    cat("\nAgenda stage, negative binomial by Congress --", k, " n =", nobs(m),
        " theta =", round(m$theta, 2), "\n")
    print(round(summary(m)$coefficients, 3))
    if (length(attr(m, "fit_warnings")))
      cat("  fit warnings:", attr(m, "fit_warnings"), sep = "\n    ")
  }
  cat("\nFloor votes, Poisson by Congress  n =", nobs(m_stage_floor_pois),
      " Pearson dispersion =", round(floor_pois_dispersion, 2), "\n")
  print(round(summary(m_stage_floor_pois)$coefficients, 3))

  cat("\nREP coefficient (p) across specifications\n")
  print(rbind(
    "OLS, Congress"              = sapply(stage_models, coef_p, "REP"),
    "NB, Congress"               = sapply(stage_models_nb, coef_p, "REP"),
    "OLS, Congress, display"     = c(NA, sapply(stage_models_alt$display$ols, coef_p, "REP")),
    "NB, Congress, display"      = c(NA, sapply(stage_models_alt$display$nb, coef_p, "REP")),
    "OLS, Congress, all"         = c(NA, sapply(stage_models_alt$all$ols, coef_p, "REP")),
    "NB, Congress, all"          = c(NA, sapply(stage_models_alt$all$nb, coef_p, "REP")),
    "OLS, annual"                = sapply(stage_models_annual, coef_p, "REP"),
    "NB, annual"                 = sapply(stage_models_annual_nb, coef_p, "REP")
  ))
  fw <- c(lapply(stage_models_alt, function(x) lapply(x$nb, attr, "fit_warnings")),
          annual = list(lapply(stage_models_annual_nb, attr, "fit_warnings")))
  fw <- unlist(fw)
  if (length(fw)) { cat("\nNB fit warnings (robustness fits):\n"); print(fw) }

  cat("\nREP x post (from the", break_congress, "th Congress) interaction models\n")
  for (k in names(break_models)) {
    po  <- break_post_effect(break_models[[k]])
    pon <- break_post_effect(break_models_nb[[k]])
    cat(sprintf("%-10s OLS: pre %s  x post %s  post effect %7.2f (p %.3f) | count: pre %s  x post %s  post effect %6.2f (p %.3f)\n",
                k, coef_p(break_models[[k]], "REP"), coef_p(break_models[[k]], "REP:post"),
                po["est"], po["p"],
                coef_p(break_models_nb[[k]], "REP"), coef_p(break_models_nb[[k]], "REP:post"),
                pon["est"], pon["p"]))
  }
  cat("\nRecursive REP estimates (annual, 1974-T), selected end years\n")
  print(rep_recursive |> filter(end_year %in% c(2000, 2004, 2005, 2006, 2007, 2008, 2012, 2016, 2020, 2024)) |>
          mutate(across(c(b, se, p), \(x) round(x, 3))) |>
          select(stage, end_year, n, b, se, p), row.names = FALSE)

  cat("\nSup-F break tests, OLS, fixed-regressor bootstrap",
      "(joint = intercept + REP; slope = REP only, level shift allowed)\n")
  print(break_test_results, row.names = FALSE)
}
