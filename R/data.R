#' Simulated weekly marketing-mix data
#'
#' A simulated geo-level panel used to demonstrate meridianR: weekly conversions
#' and marketing activity across four regions over two years. Conversions are
#' generated from a dominant, structured baseline (level, trend, and annual
#' seasonality) plus media effects with geometric adstock and Hill saturation and
#' a price control, so a fitted model recovers a good fit and a realistic media
#' contribution (~10-15%). It is **not** real data.
#'
#' @format A data frame with 416 rows (4 regions x 104 weeks) and 9 columns:
#' \describe{
#'   \item{region}{Geo identifier: "North", "South", "East", or "West".}
#'   \item{week}{Week start date (a `Date`).}
#'   \item{conversions}{Weekly KPI (conversions).}
#'   \item{population}{Region population, constant over time.}
#'   \item{tv_spend}{TV media spend.}
#'   \item{tv_impressions}{TV impressions (media execution metric).}
#'   \item{search_spend}{Search media spend.}
#'   \item{search_clicks}{Search clicks (media execution metric).}
#'   \item{price_index}{Price index control variable.}
#' }
#' @source Simulated; see `data-raw/sales.R`.
"sales"

#' Simulated weekly data for full-funnel modelling
#'
#' A simulated geo-level panel for demonstrating full-funnel (two-stage)
#' models: weekly conversions, branded search volume and three paid channels
#' across six regions over two years. Branded search volume (`bgqv`) is both a
#' mediator for Video (Video builds brand interest, people search for the
#' brand, then convert) and a confounder for Search (Search spend follows
#' brand interest). Single-stage models misattribute these effects; see
#' [funnel_config()] and [full_funnel_analyzer()]. It is **not** real data.
#'
#' The true effects, computed from noiseless counterfactuals, are attached as
#' `attr(funnel_sales, "truth")`, a list with
#' \describe{
#'   \item{effects}{A data frame of incremental conversions per channel split
#'     into `direct` and `indirect` (through branded search), their `total`,
#'     and the matching ROIs (`roi_total`, `roi_direct`, `roi_indirect`).}
#'   \item{params}{The simulation's adstock, Hill and effect-size parameters.}
#'   \item{bgqv_share}{The share of conversions driven by branded search.}
#'   \item{revenue_per_conversion}{Revenue per conversion used for ROI (40).}
#' }
#'
#' @format A data frame with 624 rows (6 regions x 104 weeks) and 13 columns:
#' \describe{
#'   \item{geo}{Geo identifier, "Region1" to "Region6".}
#'   \item{week}{Week start date (a `Date`).}
#'   \item{population}{Region population, constant over time.}
#'   \item{conversions}{Weekly KPI (conversions).}
#'   \item{revenue_per_conversion}{Revenue per conversion (constant 40).}
#'   \item{bgqv}{Branded search volume: the mediator.}
#'   \item{generic_gqv}{Generic (category) search volume: a control.}
#'   \item{video_impressions,video_spend}{Video impressions and spend (upper funnel).}
#'   \item{search_clicks,search_spend}{Search clicks and spend (lower funnel).}
#'   \item{social_impressions,social_spend}{Social impressions and spend.}
#' }
#' @source Simulated; see `data-raw/funnel_sales.R`.
#' @examples
#' head(funnel_sales)
#' attr(funnel_sales, "truth")$effects
"funnel_sales"
