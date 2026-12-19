# Weekend RN staffing in Illinois | MATH 564
# Save beside analysis.R in the repository root. From that folder run:
#   source("plot_staffing_results.R")    or    Rscript plot_staffing_results.R
# Uses base R and the CSVs produced by analysis.R. Writes seven PNGs into
# figures/expanded and also displays each figure in an interactive R session.

plot_staffing_results <- function(root = ".") {
  result_dir <- file.path(root, "results")
  out <- file.path(root, "figures", "expanded")
  read_result <- function(name) {
    file <- file.path(result_dir, paste0(name, ".csv"))
    if (!file.exists(file)) stop("Missing ", file, ". Run from the repository root with its results folder present.")
    read.csv(file, stringsAsFactors = FALSE)
  }

  training <- read_result("training_panel")
  diagnostics <- read_result("diagnostics")
  overall <- read_result("overall")
  weekly <- read_result("weekly_metrics")
  quarters <- read_result("quarters")
  reduced <- read_result("matched_history_ablation")
  groups <- read_result("census_groups")

  if (!dir.exists(out) && !dir.create(out, recursive = TRUE)) stop("Cannot create ", out)
  blue <- "#153FA0"
  red <- "#B42C39"
  gray <- "#5F6065"
  ink <- "#171719"
  basic_names <- c(basic = "Original regression", rolling4 = "Four-week average",
                   final = "Full regression")
  cols <- c(basic = gray, rolling4 = red, final = blue)
  setup <- function() par(mar = c(4.5, 5, 3.8, 2), las = 1, bty = "l", mgp = c(2.35, 0.8, 0),
                          col.axis = ink, col.lab = ink, col.main = ink)
  save_plot <- function(name, draw) {
    dest <- file.path(out, paste0(name, ".png"))
    png(dest, width = 1800, height = 1000, res = 170, bg = "white")
    tryCatch({setup(); draw()}, finally = dev.off())
    if (interactive()) {setup(); draw()}
    message("Saved ", dest)
  }

  # A single training example illustrates the units and the fitted error.
  example <- subset(training, PROVNUM == "145000" & saturday == "2025-04-19")
  ex_fit <- subset(diagnostics, PROVNUM == "145000" & saturday == "2025-04-19")
  stopifnot(nrow(example) == 1L, nrow(ex_fit) == 1L,
            abs(example$Y - ex_fit$observed) < 1e-8)
  save_plot("01_one_home_one_weekend", function() {
    values <- c(example$W, ex_fit$fitted, example$Y)
    labels <- c("Mon-Thu observed", "Weekend fitted", "Weekend observed")
    par(mar = c(4.5, 10.4, 4.2, 1.5))
    plot(values, 3:1, type = "n", xlim = c(0, max(values) * 1.23), ylim = c(0.6, 3.4),
         yaxt = "n", xlab = "Paid RN minutes per resident-day", ylab = "",
         main = "One home, one weekend")
    axis(2, 3:1, labels, tick = FALSE)
    segments(0, 3:1, values, 3:1, col = "grey83", lwd = 2)
    points(values, 3:1, pch = c(16, 17, 16), col = c(gray, red, blue), cex = 1.6)
    text(values, 3:1, sprintf("%.2f", values), pos = 4)
    mtext("Facility 145000  |  April 19-20, 2025  |  Training example", side = 3, line = 0.5)
  })

  # The reduced regression was fitted on exactly the full model's training rows.
  select_mae <- function(tab, method) {
    ans <- tab$mae[tab$budget == 10 & tab$method == method]
    stopifnot(length(ans) == 1L, is.finite(ans))
    ans
  }
  save_plot("02_value_of_four_week_history", function() {
    errors <- c(select_mae(reduced, "final"), select_mae(overall, "rolling4"),
                select_mae(overall, "final"))
    par(mar = c(4.5, 14, 4.2, 1.5))
    plot(errors, 3:1, type = "n", xlim = c(0, max(errors) * 1.18), ylim = c(0.6, 3.4),
         yaxt = "n", xlab = "Mean absolute error (RN minutes per resident-day)", ylab = "",
         main = "How much did four weeks of history add?")
    axis(2, 3:1, c("Regression without history*", "Four-week average alone",
                   "Full regression"), tick = FALSE)
    points(errors, 3:1, pch = c(15, 17, 16), col = c(gray, red, blue), cex = 1.5)
    text(errors, 3:1, sprintf("%.2f", errors), pos = 4)
    mtext("*Four-week average omitted; last weekend retained. Lower error is better.",
          side = 1, line = 3.6, cex = 0.8)
  })

  save_plot("03_weekly_forecast_error", function() {
    w <- subset(weekly, budget == 10 & method %in% names(basic_names))
    w$date <- as.Date(w$saturday)
    plot(range(w$date), range(w$mae), type = "n", xlab = "Weekend starting date",
         ylab = "Mean absolute error\n(RN minutes per resident-day)",
         main = "Forecast error on each held-out weekend")
    for (k in seq_along(basic_names)) {
      s <- w[w$method == names(basic_names)[k], ]
      s <- s[order(s$date), ]
      lines(s$date, s$mae, col = cols[k], lty = c(3, 2, 1)[k], lwd = 2)
    }
    legend("top", inset = c(0, -0.035), xpd = NA, horiz = TRUE, bty = "n",
           legend = unname(basic_names), col = cols, lty = c(3, 2, 1), lwd = 2, cex = 0.82)
  })

  save_plot("04_regression_diagnostics", function() {
    op <- par(mfrow = c(1, 2), mar = c(4.5, 4.8, 3, 1.5))
    on.exit(par(op))
    plot(diagnostics$fitted, diagnostics$residual, pch = 16, cex = 0.45,
                  col = adjustcolor(blue, alpha.f = 0.18),
                  xlab = "Fitted weekend coverage", ylab = "Residual (observed - fitted)",
                  main = "Residuals vs. fitted")
    abline(h = 0, col = red, lwd = 2)
    qqnorm(diagnostics$residual, pch = 20, cex = 0.45, col = blue,
           main = "Normal Q-Q plot", ylab = "Ordered training residuals")
    qqline(diagnostics$residual, col = red, lwd = 2)
  })

  save_plot("05_top_ten_by_quarter", function() {
    q <- subset(quarters, budget == 10 & method %in% c("final", "rolling4"))
    a <- q[q$method == "rolling4", ]; a <- a[order(a$quarter), ]
    b <- q[q$method == "final", ]; b <- b[match(a$quarter, b$quarter), ]
    w <- subset(weekly, budget == 10 & method == "final")
    slots <- as.integer(table(w$quarter)[a$quarter]) * 10
    stopifnot(!anyNA(b$hits), !anyNA(slots))
    y <- rev(seq_len(nrow(a)))
    span <- range(c(a$hits, b$hits))
    plot(span + c(-3, 3), range(y) + c(-0.6, 0.6), type = "n", yaxt = "n", ylab = "",
         xlab = "Correctly flagged top-ten facility-weekends", main = "Friday shortlist results by quarter")
    axis(2, y, a$quarter, tick = FALSE)
    segments(a$hits, y, b$hits, y, col = "grey70", lwd = 2)
    points(a$hits, y, col = red, pch = 17, cex = 1.4)
    points(b$hits, y, col = blue, pch = 16, cex = 1.4)
    text(a$hits, y, a$hits, pos = 1, col = red)
    text(b$hits, y, b$hits, pos = 3, col = blue)
    legend("top", inset = c(0, -0.035), xpd = NA, horiz = TRUE, bty = "n",
           c("Four-week average", "Full regression"), pch = c(17, 16), col = c(red, blue))
    mtext(paste("Available review slots by quarter:", paste(slots, collapse = " / ")),
          side = 1, line = 3.6, cex = 0.8)
  })

  save_plot("06_review_budget", function() {
    w <- subset(weekly, method %in% c("rolling4", "final"))
    totals <- aggregate(cbind(hits, budget_slots = budget) ~ method + budget, w, sum)
    totals$pct <- 100 * totals$hits / totals$budget_slots
    budgets <- sort(unique(totals$budget))
    plot(range(budgets), range(totals$pct) + c(-2, 2), type = "n", xaxt = "n",
         xlab = "Homes reviewed each Friday", ylab = "Actual top-k drops captured (%)",
         main = "What changes with the review budget?")
    axis(1, budgets)
    for (m in c("rolling4", "final")) {
      s <- totals[totals$method == m, ]; s <- s[order(s$budget), ]
      lines(s$budget, s$pct, col = cols[m], lty = if (m == "final") 1 else 2, lwd = 2)
      points(s$budget, s$pct, col = cols[m], pch = if (m == "final") 1 else 17,
             cex = if (m == "final") 1.8 else 1)
    }
    legend("topleft", bty = "n", c("Four-week average", "Full regression"), pch = c(17, 1),
           lty = c(2, 1), col = cols[c("rolling4", "final")])
  })

  save_plot("07_error_by_home_size", function() {
    g <- groups[match(c("under_50", "50_to_under_100", "100_plus"), groups$size), ]
    stopifnot(all(is.finite(g$final_error)))
    labels <- sprintf("%s (n = %s)", c("Under 50", "50 to <100", "100 or more"),
                      format(g$cases, big.mark = ",", trim = TRUE))
    par(mar = c(4.5, 12.5, 4.2, 1.5))
    plot(c(0, max(g$rolling_error, g$final_error) * 1.15), c(0.55, 3.45), type = "n",
         yaxt = "n", xlab = "Mean absolute error (RN minutes per resident-day)", ylab = "",
         main = "Forecast error by weekday resident count")
    axis(2, 3:1, labels, tick = FALSE)
    segments(g$rolling_error, 3:1, g$final_error, 3:1, col = "grey70", lwd = 2)
    points(g$rolling_error, 3:1, col = red, pch = 17, cex = 1.3)
    points(g$final_error, 3:1, col = blue, pch = 16, cex = 1.3)
    legend("top", inset = c(0, -0.035), xpd = NA, horiz = TRUE, bty = "n",
           c("Four-week average", "Full regression"), pch = c(17, 16), col = c(red, blue))
    mtext("n counts held-out facility-weekends in each group.", side = 1, line = 3.6, cex = 0.8)
  })
  invisible(out)
}

plot_staffing_results()
