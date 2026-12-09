source("analysis/chicago-road-safety/helpers.R")
library(ggplot2)
nodes <- data.frame(id = c("X","T","Y","S","U"),
  label = c("X: place, season,\nweekday, hour,\nspeed limit, road type", "T: rain vs clear", "Y: fatal / incapacitating\ninjury (severe crash)", "S: crash occurs &\nis recorded + located", "U: unobserved\n(driving behavior,\ntraffic volume)"),
  x = c(0, -2, 2, 0, 3.4), y = c(1.8, 0, 0, -1.6, -1.6), stringsAsFactors = FALSE)
edges <- data.frame(from = c("X","X","T","T","X","Y","U","U"), to = c("T","Y","Y","S","S","S","S","Y"),
  type = c("solid","solid","solid","dashed","dashed","dashed","dotted","dotted"))
e <- merge(merge(edges, nodes, by.x = "from", by.y = "id"), nodes, by.x = "to", by.y = "id", suffixes = c("", "_to"))
# 沿边缩短端点，让箭头露在标签外
sh <- function(a, b, d) { v <- c(b[1]-a[1], b[2]-a[2]); l <- sqrt(sum(v^2)); a + v / l * d }
for (i in seq_len(nrow(e))) {
  a <- c(e$x[i], e$y[i]); b <- c(e$x_to[i], e$y_to[i])
  s1 <- sh(a, b, 0.75); s2 <- sh(b, a, 0.75)
  e$x[i] <- s1[1]; e$y[i] <- s1[2]; e$x_to[i] <- s2[1]; e$y_to[i] <- s2[2]
}
p <- ggplot() +
  geom_segment(data = e, aes(x = x, y = y, xend = x_to, yend = y_to, linetype = type),
    arrow = arrow(length = unit(3, "mm"), type = "closed"), linewidth = 0.6, colour = "grey30") +
  geom_label(data = nodes, aes(x, y, label = label, fill = id == "S"), size = 3.4, linewidth = 0.4, lineheight = 0.95) +
  scale_fill_manual(values = c("grey96", "#fde2c8"), guide = "none") +
  scale_linetype_manual(values = c(solid = "solid", dashed = "longdash", dotted = "dotted"), guide = "none") +
  coord_cartesian(xlim = c(-3.6, 4.6), ylim = c(-2.2, 2.4)) +
  labs(title = "Weather study DAG: only recorded crashes (S = 1) are observed",
       subtitle = "Dashed/dotted edges: selection into the crash sample. Conditioning on S can bias the T-Y comparison.") +
  theme_void(base_size = 11) + theme(plot.title = element_text(face = "bold"), plot.margin = margin(8, 8, 8, 8))
ggsave(file.path(P$pub, "figures", "dag.svg"), p, width = 8, height = 5.2)
ggsave(file.path(P$pub, "figures", "dag.png"), p, width = 8, height = 5.2, dpi = 160)
