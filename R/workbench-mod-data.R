# Workbench data module: the data source, column roles, the channel table
# (one row per channel: label, media column, spend column), validation, and
# previews.

.wb_data_source_choices <- function(source) {
  choices <- c("Simulated sales data (meridianR::sales)" = "sales",
               "Simulated full-funnel data (meridianR::funnel_sales)" = "funnel_sales",
               "Upload a CSV file" = "upload")
  if (!source %in% c("package:sales", "package:funnel_sales")) {
    label <- if (startsWith(source %||% "", "file:")) {
      paste0("File: ", basename(sub("^file:", "", source)))
    } else {
      "Data passed to the app"
    }
    choices <- c(stats::setNames("initial", label), choices)
  }
  choices
}

.wb_data_ui <- function(id, initial) {
  ns <- shiny::NS(id)
  m <- initial$mapping
  cols <- names(initial$data)
  num <- .wb_numeric_columns(initial$data)
  source_choices <- .wb_data_source_choices(initial$source)
  source_selected <- switch(initial$source %||% "",
    "package:sales" = "sales", "package:funnel_sales" = "funnel_sales", source_choices[[1]])
  shiny::tagList(
    .wb_learn_panel("data"),
    shiny::conditionalPanel("input.funnel == 'funnel'", ns = ns, .wb_learn_panel("funnel")),
    bslib::layout_columns(
      col_widths = c(4, 8),
      shiny::div(
      bslib::card(
        bslib::card_header("Data and columns"),
        shiny::radioButtons(ns("source"), "Data", choices = source_choices, selected = source_selected),
        shiny::conditionalPanel(
          "input.source == 'upload'", ns = ns,
          shiny::fileInput(ns("file"), NULL, accept = ".csv", placeholder = "Long format: one row per geo and time")
        ),
        shiny::selectInput(ns("kpi"), "KPI", choices = num, selected = m$kpi),
        shiny::radioButtons(
          ns("kpi_type"), "KPI type",
          choices = c("Non-revenue (conversions, units)" = "non_revenue", "Revenue" = "revenue"),
          selected = m$kpi_type, inline = TRUE
        ),
        shiny::conditionalPanel(
          "input.kpi_type == 'non_revenue'", ns = ns,
          shiny::selectInput(
            ns("revenue_per_kpi"), "Revenue per KPI unit (optional)",
            choices = c("(none)" = "", num), selected = m$revenue_per_kpi %||% ""
          )
        ),
        shiny::selectInput(ns("time"), "Time", choices = cols, selected = m$time),
        shiny::checkboxInput(ns("national"), "National data (no geo column)", value = isTRUE(m$national)),
        shiny::conditionalPanel(
          "!input.national", ns = ns,
          shiny::selectInput(ns("geo"), "Geo", choices = cols, selected = m$geo),
          shiny::selectInput(ns("population"), "Population", choices = num, selected = m$population)
        ),
        shiny::selectizeInput(ns("controls"), "Controls (optional)", choices = num,
                              selected = m$controls, multiple = TRUE)
      ),
      bslib::card(
        bslib::card_header("Model"),
        shiny::radioButtons(
          ns("funnel"), NULL,
          choices = c("Single stage" = "single", "Full funnel (two stages)" = "funnel"),
          selected = if (isTRUE(m$funnel)) "funnel" else "single", inline = TRUE
        ),
        shiny::conditionalPanel(
          "input.funnel == 'funnel'", ns = ns,
          shiny::p(class = "wb-hint",
            "Stage 1 models the mediator (such as branded search) from the upper-funnel channels.",
            "Stage 2 models the KPI from all channels, with the mediator as a linear organic input.",
            "Full-funnel analysis needs Meridian 2.2 or later."),
          shiny::selectInput(ns("mediator"), "Mediator column", choices = c("(choose)" = "", num),
                             selected = m$mediator %||% ""),
          shiny::checkboxGroupInput(ns("mediator_channels"), "Stage 1 channels (drive the mediator)",
                                    choices = m$channels$channel, selected = m$mediator_channels, inline = TRUE),
          shiny::selectizeInput(ns("mediator_controls"), "Stage 1 controls (optional)", choices = num,
                                selected = m$mediator_controls, multiple = TRUE),
          shiny::p(class = "wb-hint", "Confounders of the upper-funnel media and the mediator.")
        )
      )
      ),
      shiny::tagList(
        bslib::card(
          bslib::card_header("Paid media channels"),
          shiny::p(class = "wb-hint",
            "One row per channel. The media column is the execution metric (impressions, clicks);",
            "leave it as \"(use spend)\" to model spend directly. Row order is the channel order Meridian uses."),
          shiny::uiOutput(ns("channel_rows")),
          shiny::div(shiny::actionButton(ns("add_channel"), "Add channel", class = "btn-sm btn-outline-primary"))
        ),
        bslib::card(
          bslib::card_header("Checks"),
          shiny::uiOutput(ns("issues"))
        ),
        bslib::navset_card_underline(
          title = "Preview",
          bslib::nav_panel("KPI", shiny::plotOutput(ns("kpi_plot"), height = 260)),
          bslib::nav_panel("Spend", shiny::plotOutput(ns("spend_plot"), height = 260)),
          bslib::nav_panel("Rows", shiny::tableOutput(ns("rows")))
        )
      )
    )
  )
}

.wb_rows_with_ids <- function(channels, start = 1L) {
  n <- nrow(channels)
  data.frame(
    id = seq.int(start, length.out = n),
    channel = channels$channel, media = channels$media, spend = channels$spend,
    stringsAsFactors = FALSE
  )
}

.wb_channel_row_ui <- function(ns, row, num) {
  id <- row$id
  media <- if (is.na(row$media)) "" else row$media
  shiny::div(
    class = "wb-channel-row",
    shiny::textInput(ns(paste0("ch_label_", id)), NULL, value = row$channel, placeholder = "Label"),
    shiny::selectInput(ns(paste0("ch_media_", id)), NULL, choices = c("(use spend)" = "", num), selected = media),
    shiny::selectInput(ns(paste0("ch_spend_", id)), NULL, choices = num, selected = row$spend),
    shiny::tags$button(
      type = "button", class = "btn btn-sm btn-outline-danger wb-remove", title = "Remove channel",
      onclick = sprintf("Shiny.setInputValue('%s', %d, {priority: 'event'})", ns("remove_channel"), id),
      "\u00d7"
    )
  )
}

.wb_data_server <- function(id, initial) {
  shiny::moduleServer(id, function(input, output, session) {
    ns <- session$ns
    sales <- get("sales", envir = asNamespace("meridianR"))
    funnel_sales <- get("funnel_sales", envir = asNamespace("meridianR"))
    current <- shiny::reactiveVal(initial$data)
    source <- shiny::reactiveVal(initial$source)
    rows <- shiny::reactiveVal(.wb_rows_with_ids(initial$mapping$channels))
    next_id <- nrow(initial$mapping$channels) + 1L
    rows_version <- shiny::reactiveVal(0L)
    load_error <- shiny::reactiveVal(NULL)
    # The mapping last applied; inputs fall back to it until the browser has
    # sent them (and in testServer()).
    applied <- shiny::reactiveVal(initial$mapping)

    # Copy the values typed into the channel rows back into `rows` before the
    # rows are re-rendered.
    snapshot <- function() {
      r <- rows()
      if (!nrow(r)) return(r)
      r$channel <- vapply(seq_len(nrow(r)), function(i) input[[paste0("ch_label_", r$id[[i]])]] %||% r$channel[[i]], character(1))
      r$media <- vapply(seq_len(nrow(r)), function(i) {
        v <- input[[paste0("ch_media_", r$id[[i]])]]
        if (is.null(v)) r$media[[i]] else if (nzchar(v)) v else NA_character_
      }, character(1))
      r$spend <- vapply(seq_len(nrow(r)), function(i) input[[paste0("ch_spend_", r$id[[i]])]] %||% r$spend[[i]], character(1))
      rows(r)
      r
    }
    set_rows <- function(channels) {
      rows(.wb_rows_with_ids(channels, start = next_id))
      next_id <<- next_id + nrow(channels)
      rows_version(rows_version() + 1L)
    }

    apply_mapping <- function(m, df) {
      applied(m)
      cols <- names(df)
      num <- .wb_numeric_columns(df)
      shiny::updateSelectInput(session, "kpi", choices = num, selected = m$kpi)
      shiny::updateRadioButtons(session, "kpi_type", selected = m$kpi_type)
      shiny::updateSelectInput(session, "revenue_per_kpi", choices = c("(none)" = "", num), selected = m$revenue_per_kpi %||% "")
      shiny::updateSelectInput(session, "time", choices = cols, selected = m$time)
      shiny::updateCheckboxInput(session, "national", value = isTRUE(m$national))
      shiny::updateSelectInput(session, "geo", choices = cols, selected = m$geo)
      shiny::updateSelectInput(session, "population", choices = num, selected = m$population)
      shiny::updateSelectizeInput(session, "controls", choices = num, selected = m$controls)
      shiny::updateRadioButtons(session, "funnel", selected = if (isTRUE(m$funnel)) "funnel" else "single")
      shiny::updateSelectInput(session, "mediator", choices = c("(choose)" = "", num), selected = m$mediator %||% "")
      shiny::updateCheckboxGroupInput(session, "mediator_channels", choices = m$channels$channel,
                                      selected = m$mediator_channels %||% character(), inline = TRUE)
      shiny::updateSelectizeInput(session, "mediator_controls", choices = num, selected = m$mediator_controls)
      set_rows(m$channels)
    }
    set_data <- function(df, src) {
      load_error(NULL)
      current(df)
      source(src)
      apply_mapping(.wb_guess_mapping(df), df)
    }

    shiny::observeEvent(input$source, {
      switch(input$source,
        sales = set_data(sales, "package:sales"),
        funnel_sales = set_data(funnel_sales, "package:funnel_sales"),
        initial = set_data(initial$data, initial$source),
        upload = if (!is.null(input$file)) load_file(input$file)
      )
    }, ignoreInit = TRUE)

    load_file <- function(file) {
      df <- tryCatch(utils::read.csv(file$datapath, check.names = FALSE), error = function(e) e)
      if (inherits(df, "error") || !nrow(df)) {
        load_error(if (inherits(df, "error")) conditionMessage(df) else "The file has no rows.")
        return(invisible())
      }
      set_data(df, paste0("file:", file$name))
    }
    shiny::observeEvent(input$file, load_file(input$file))

    shiny::observeEvent(input$add_channel, {
      r <- snapshot()
      num <- .wb_numeric_columns(current())
      unused <- setdiff(num, c(r$spend, r$media, input$kpi))
      new <- data.frame(channel = paste("Channel", nrow(r) + 1L), media = NA_character_,
                        spend = if (length(unused)) unused[[1]] else num[[1]], stringsAsFactors = FALSE)
      rows(rbind(r, .wb_rows_with_ids(new, start = next_id)))
      next_id <<- next_id + 1L
      rows_version(rows_version() + 1L)
    })
    shiny::observeEvent(input$remove_channel, {
      r <- snapshot()
      rows(r[r$id != input$remove_channel, , drop = FALSE])
      rows_version(rows_version() + 1L)
    })

    output$channel_rows <- shiny::renderUI({
      rows_version()
      r <- shiny::isolate(rows())
      num <- .wb_numeric_columns(shiny::isolate(current()))
      if (!nrow(r)) return(shiny::p(class = "text-muted", "No channels yet."))
      shiny::tagList(
        shiny::div(class = "wb-channel-row wb-channel-head",
          shiny::span("Channel"), shiny::span("Media column"), shiny::span("Spend column"), shiny::span()),
        lapply(seq_len(nrow(r)), function(i) .wb_channel_row_ui(ns, r[i, ], num))
      )
    })

    channels <- shiny::reactive({
      rows_version()
      r <- rows()
      if (!nrow(r)) {
        return(data.frame(channel = character(), media = character(), spend = character(), stringsAsFactors = FALSE))
      }
      label <- vapply(seq_len(nrow(r)), function(i) trimws(input[[paste0("ch_label_", r$id[[i]])]] %||% r$channel[[i]]), character(1))
      media <- vapply(seq_len(nrow(r)), function(i) {
        v <- input[[paste0("ch_media_", r$id[[i]])]]
        if (is.null(v)) r$media[[i]] else if (nzchar(v)) v else NA_character_
      }, character(1))
      spend <- vapply(seq_len(nrow(r)), function(i) input[[paste0("ch_spend_", r$id[[i]])]] %||% r$spend[[i]], character(1))
      data.frame(channel = label, media = media, spend = spend, stringsAsFactors = FALSE)
    })

    # Keep the Stage 1 channel choices in step with the channel table.
    shiny::observe({
      labels <- channels()$channel
      chosen <- shiny::isolate(input$mediator_channels %||% applied()$mediator_channels)
      shiny::updateCheckboxGroupInput(session, "mediator_channels", choices = labels,
                                      selected = intersect(chosen, labels), inline = TRUE)
    })

    mapping <- shiny::reactive({
      a <- applied()
      kpi_type <- input$kpi_type %||% a$kpi_type
      rpk <- input$revenue_per_kpi %||% a$revenue_per_kpi %||% ""
      funnel <- identical(input$funnel %||% (if (isTRUE(a$funnel)) "funnel" else "single"), "funnel")
      mediator <- input$mediator %||% a$mediator %||% ""
      labels <- channels()$channel
      list(
        kpi = input$kpi %||% a$kpi,
        kpi_type = kpi_type,
        revenue_per_kpi = if (identical(kpi_type, "non_revenue") && nzchar(rpk)) rpk else NULL,
        time = input$time %||% a$time,
        geo = input$geo %||% a$geo,
        population = input$population %||% a$population,
        national = isTRUE(input$national %||% a$national),
        controls = input$controls %||% character(),
        channels = channels(),
        funnel = funnel,
        mediator = if (funnel && nzchar(mediator)) mediator else NULL,
        mediator_channels = if (funnel) intersect(input$mediator_channels %||% a$mediator_channels, labels) else NULL,
        mediator_controls = if (funnel) input$mediator_controls %||% character() else NULL
      )
    })

    issues <- shiny::reactive(c(load_error(), .wb_mapping_issues(current(), mapping())))

    output$issues <- shiny::renderUI({
      problems <- issues()
      if (length(problems)) {
        return(shiny::div(class = "alert alert-danger mb-0",
          shiny::tags$ul(class = "mb-0", lapply(problems, shiny::tags$li))))
      }
      s <- .wb_data_summary(current(), mapping())
      shiny::div(class = "alert alert-success mb-0", s)
    })

    output$kpi_plot <- shiny::renderPlot({
      m <- mapping()
      shiny::req(!length(issues()))
      .wb_plot_kpi(current(), m)
    }, res = 96)
    output$spend_plot <- shiny::renderPlot({
      m <- mapping()
      shiny::req(!length(issues()))
      .wb_plot_spend(current(), m)
    }, res = 96)
    output$rows <- shiny::renderTable(utils::head(current(), 10), striped = TRUE, spacing = "xs")

    list(data = current, source = source, mapping = mapping, issues = issues)
  })
}

# Problems that would stop Meridian from building the input data.
.wb_mapping_issues <- function(data, m) {
  out <- character()
  cols <- names(data)
  is_num <- function(col) col %in% cols && is.numeric(data[[col]])
  ch <- m$channels
  if (!is_string(m$kpi) || !is_num(m$kpi)) out <- c(out, "Choose a numeric KPI column.")
  if (!is_string(m$time) || !m$time %in% cols) {
    out <- c(out, "Choose a time column.")
  } else {
    parsed <- tryCatch(as.Date(as.character(data[[m$time]])), error = function(e) NA)
    if (anyNA(parsed)) out <- c(out, sprintf("The time column '%s' must hold dates (YYYY-MM-DD).", m$time))
  }
  if (!isTRUE(m$national)) {
    if (!is_string(m$geo) || !m$geo %in% cols) out <- c(out, "Choose a geo column, or tick national data.")
    if (!is_string(m$population) || !is_num(m$population)) out <- c(out, "Choose a numeric population column.")
  }
  if (!nrow(ch)) {
    out <- c(out, "Add at least one paid media channel.")
  } else {
    if (any(!nzchar(ch$channel)) || anyDuplicated(ch$channel)) {
      out <- c(out, "Channel labels must be unique and non-empty.")
    }
    bad <- c(ch$spend, stats::na.omit(ch$media))
    bad <- unique(bad[!vapply(bad, is_num, logical(1))])
    if (length(bad)) out <- c(out, sprintf("Media and spend columns must be numeric: %s.", paste(bad, collapse = ", ")))
    if (anyDuplicated(ch$spend)) out <- c(out, "Each channel needs its own spend column.")
  }
  if (isTRUE(m$funnel)) {
    if (!is_string(m$mediator)) {
      out <- c(out, "Choose the mediator column for the full-funnel model.")
    } else if (!is_num(m$mediator)) {
      out <- c(out, "The mediator column must be numeric.")
    }
    if (!length(m$mediator_channels)) out <- c(out, "Choose at least one Stage 1 channel (the channels that drive the mediator).")
    if (length(m$mediator) && m$mediator %in% m$mediator_controls) {
      out <- c(out, "The mediator cannot also be a Stage 1 control.")
    }
    bad <- setdiff(m$mediator_controls, cols[vapply(cols, is_num, logical(1))])
    if (length(bad)) out <- c(out, sprintf("Stage 1 controls must be numeric: %s.", paste(bad, collapse = ", ")))
  }
  roles <- c(m$kpi, if (!isTRUE(m$national)) c(m$geo, m$population), m$time, m$revenue_per_kpi, m$controls,
             ch$spend, stats::na.omit(ch$media), m$mediator)
  reused <- unique(roles[duplicated(roles)])
  if (length(reused)) out <- c(out, sprintf("A column is used for more than one role: %s.", paste(reused, collapse = ", ")))
  if (length(out)) return(out)

  keys <- if (isTRUE(m$national)) data[m$time] else data[c(m$geo, m$time)]
  if (anyDuplicated(keys)) {
    out <- c(out, if (isTRUE(m$national)) {
      "National data needs one row per time period. Untick national data or aggregate first."
    } else {
      "Each geo and time combination must appear once."
    })
  }
  used <- c(m$kpi, m$time, if (!isTRUE(m$national)) c(m$geo, m$population), m$revenue_per_kpi, m$controls,
            ch$spend, stats::na.omit(ch$media), m$mediator, m$mediator_controls)
  missing <- used[vapply(used, function(col) anyNA(data[[col]]), logical(1))]
  if (length(missing)) out <- c(out, sprintf("Columns with missing values: %s.", paste(missing, collapse = ", ")))
  out
}

.wb_data_summary <- function(data, m) {
  times <- as.Date(as.character(data[[m$time]]))
  geo_text <- if (isTRUE(m$national)) "national" else paste(length(unique(data[[m$geo]])), "geos")
  out <- sprintf("%s, %d time periods (%s to %s), %d paid channels.",
                 geo_text, length(unique(times)), format(min(times)), format(max(times)), nrow(m$channels))
  if (isTRUE(m$funnel)) {
    out <- paste0(out, sprintf(" Full funnel: Stage 1 %s ~ %s; Stage 2 %s ~ all channels + %s.",
                               m$mediator, paste(m$mediator_channels, collapse = ", "), m$kpi, m$mediator))
  }
  out
}

.wb_plot_kpi <- function(data, m) {
  d <- stats::aggregate(list(kpi = data[[m$kpi]]), by = list(time = as.Date(as.character(data[[m$time]]))), FUN = sum)
  ggplot(d, aes(x = .data$time, y = .data$kpi)) +
    geom_line(colour = meridian_colors[1]) +
    scale_y_continuous(labels = scales::label_comma()) +
    labs(x = NULL, y = m$kpi, title = if (isTRUE(m$national)) "KPI" else "KPI, summed over geos") +
    theme_meridian(11)
}

.wb_plot_spend <- function(data, m) {
  ch <- m$channels
  time <- as.Date(as.character(data[[m$time]]))
  d <- do.call(rbind, lapply(seq_len(nrow(ch)), function(i) {
    s <- stats::aggregate(list(spend = data[[ch$spend[[i]]]]), by = list(time = time), FUN = sum)
    s$channel <- ch$channel[[i]]
    s
  }))
  ggplot(d, aes(x = .data$time, y = .data$spend, colour = .data$channel)) +
    geom_line() +
    scale_y_continuous(labels = scales::label_comma()) +
    scale_colour_manual(values = rep(meridian_colors, length.out = nrow(ch))) +
    labs(x = NULL, y = "Spend", colour = NULL, title = "Spend by channel") +
    theme_meridian(11)
}
