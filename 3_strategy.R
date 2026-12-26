# One stop or two? Compare predicted race time for every dry race, then simulate Hungary.
suppressPackageStartupMessages({library(dplyr); library(ggplot2); library(sandwich)})
set.seed(2025)
RUNS <- 5000
laps <- read.csv("data/clean_laps.csv"); pits <- read.csv("data/pit_stops.csv"); made <- read.csv("data/stops_made.csv")
RULE_FORCED <- c("Monaco", "Qatar")     # 2025 rules set the number of stops, so there was no free choice

# Seconds added by a stint of n laps: compound pace gap + wear growing by one step each lap
stint <- function(gap, wear, n) n * gap + wear * n * (n + 1) / 2

# Best way to split the race. Drivers must use two tyre types, so every plan has both.
one_stop <- function(b, N) { a <- 10:(N - 10); min(stint(b[1], b[3], a) + stint(0, b[2], N - a)) }
splits <- function(N) { g <- expand.grid(a = 6:(N - 12), m = 6:(N - 12)); g$k <- N - g$a - g$m; g[g$k >= 6, ] }
two_stop <- function(b, g) {
  first <- stint(b[1], b[3], g$a) + stint(0, b[2], g$m)            # medium, hard, then either
  min(first + pmin(stint(0, b[2], g$k), stint(b[1], b[3], g$k)))
}

run_race <- function(name) {
  d <- droplevels(filter(laps, race == name, compound != "SOFT")); N <- d$total_laps[1]
  if (n_distinct(d$compound) < 2) return(NULL)
  f <- lm(lap_time ~ driver + lap + compound + compound:tyre_age, d)
  if (anyNA(coef(f))) return(NULL)                                  # not enough variety to separate the effects
  terms <- c("compoundMEDIUM", "compoundHARD:tyre_age", "compoundMEDIUM:tyre_age")
  V <- vcovCL(f, cluster = paste(d$driver, d$stint))[terms, terms]
  loss <- pits$seconds_lost[pits$race == name]; g <- splits(N)
  draws <- MASS::mvrnorm(RUNS, coef(f)[terms], V)                   # uncertainty in wear
  noise <- rnorm(RUNS, 0, sigma(f) * sqrt(2 * N))                   # ordinary lap-to-lap variation, both cars
  gain <- apply(draws, 1, \(b) one_stop(b, N) - two_stop(b, g)) - sample(loss, RUNS, TRUE) + noise
  best <- one_stop(coef(f)[terms], N) - two_stop(coef(f)[terms], g) - median(loss)
  list(summary = data.frame(race = name, wear_hard = coef(f)[terms[2]], wear_medium = coef(f)[terms[3]],
         pit_loss = median(loss), gain = best, chance_two = mean(gain > 0),
         typical_stops = median(made$stops[made$race == name]), row.names = NULL), gain = gain)
}
races <- setdiff(unique(laps$race), RULE_FORCED)
res <- setNames(lapply(races, run_race), races); res <- res[!sapply(res, is.null)]
all <- bind_rows(lapply(res, `[[`, "summary")) |>
  mutate(actual = ifelse(typical_stops >= 1.5, "Two or more", "One"), right = (gain > 0) == (actual == "Two or more"))
write.csv(all, "data/strategy_by_race.csv", row.names = FALSE)
print(arrange(all, gain), digits = 2, row.names = FALSE)
cat("\nRight in", sum(all$right), "of", nrow(all), "races. Always guessing one stop:", sum(all$actual == "One"), "\n")
cat("Rank correlation of predicted gain with stops made:", round(cor(all$gain, all$typical_stops, method = "spearman"), 2), "\n")
h <- res[["Hungarian"]]; cat("Hungary: two stops faster in", round(100 * mean(h$gain > 0)), "% of runs\n")

look <- theme_minimal(base_size = 13, base_family = "Inter") +
  theme(plot.title = element_text(face = "bold", colour = "#191919"), plot.title.position = "plot",
        plot.subtitle = element_text(colour = "#666666"), plot.caption = element_text(colour = "#666666"),
        panel.grid.minor = element_blank(), axis.title = element_text(colour = "#666666"),
        legend.position = "top", legend.justification = "left", plot.margin = margin(16, 20, 12, 16))
g <- ggplot(all, aes(gain, reorder(race, gain), fill = actual)) +
  geom_vline(xintercept = 0, colour = "#666666") +
  geom_segment(aes(x = 0, xend = gain, yend = race), colour = "#cccccc", linewidth = .8) +
  geom_point(shape = 21, size = 4.5, colour = "white", stroke = .8) +
  scale_fill_manual(values = c(One = "#257de0", "Two or more" = "#f47230"), name = "What most drivers really did:") +
  scale_x_continuous(labels = \(x) ifelse(x == 0, "Even", paste0(abs(x), "s")), breaks = seq(-20, 10, 5)) +
  labs(title = "The faster tyres wear, the more a second stop pays off",
       subtitle = "Predicted seconds saved.  Left: one stop is faster.  Right: two stops are faster.", x = NULL, y = NULL,
       caption = "2025 dry races where teams had a free choice. Data: TracingInsights.") + look +
  theme(panel.grid.major.y = element_blank())
ggsave("charts/strategy_by_race.png", g, width = 9, height = 7, dpi = 200, bg = "white")

p <- 100 * mean(h$gain > 0)
g <- ggplot(data.frame(gain = h$gain), aes(gain, fill = gain > 0)) +
  geom_histogram(binwidth = 1, boundary = 0, colour = "white", linewidth = .3) +
  geom_vline(xintercept = 0, colour = "#191919") +
  scale_fill_manual(values = c("#257de0", "#f47230"), guide = "none") +
  annotate("text", x = -9, y = Inf, vjust = 2, label = sprintf("One stop wins\n%.0f%%", 100 - p), fontface = "bold", size = 4.6, colour = "#191919", lineheight = 1.1) +
  annotate("text", x = 9, y = Inf, vjust = 2, label = sprintf("Two stops win\n%.0f%%", p), fontface = "bold", size = 4.6, colour = "#191919", lineheight = 1.1) +
  scale_y_continuous(breaks = NULL, expand = expansion(c(0, .3))) + coord_cartesian(xlim = c(-15, 15)) +
  labs(title = "Hungary 2025 was close to a coin flip", subtitle = "5,000 simulated races. Norris won with one stop, just ahead of Piastri on two.",
       x = "Seconds between the two strategies", y = NULL, caption = "Data: TracingInsights. Ignores traffic and safety cars.") + look +
  theme(panel.grid.major.y = element_blank())
ggsave("charts/hungary_simulation.png", g, width = 9, height = 4.8, dpi = 200, bg = "white")
