# Base R only. Run from the unzipped project root: Rscript analysis.R
options(stringsAsFactors=FALSE)
dir.create("results", showWarnings=FALSE)
write_result <- function(x,name) write.csv(x,file.path("results",paste0(name,".csv")),row.names=FALSE)
sources <- read.csv("data/sources.csv")
read_quarter <- function(q) {
  d <- read.csv(gzfile(file.path("data",paste0(q,".csv.gz"))),colClasses=c(PROVNUM="character"))
  stopifnot(nrow(d)==sources$illinois_days[sources$quarter==q],all(d$STATE=="IL"))
  d
}
daily <- do.call(rbind,lapply(sources$quarter,read_quarter))
daily$date <- as.Date(as.character(daily$WorkDate),"%Y%m%d")
daily$dow <- as.integer(format(daily$date,"%u"))
daily$saturday <- daily$date + 6-daily$dow
keys <- c("PROVNUM","saturday")
stopifnot(!anyDuplicated(daily[c("PROVNUM","date")]),all(complete.cases(daily)),
          all(daily$Hrs_RN>=0),all(daily$MDScensus>=0))
period <- function(day_numbers) {
  x <- subset(daily, MDScensus>0 & dow %in% day_numbers)
  x$count <- 1
  g <- aggregate(cbind(Hrs_RN,MDScensus,count) ~ PROVNUM+saturday,x,sum)
  g <- subset(g,count==length(day_numbers))
  g$coverage <- 60*g$Hrs_RN/g$MDScensus
  g$census <- g$MDScensus/length(day_numbers)
  g
}
wd <- period(1:4); we <- period(6:7)
panel <- merge(transform(wd,W=coverage)[c(keys,"W","census")],
               transform(we,Y=coverage)[c(keys,"Y")],by=keys,all.x=TRUE)
panel$gap <- panel$W-panel$Y
history <- panel[c(keys,"Y","census")]
for (k in 1:4) {
  h <- history
  h$saturday <- h$saturday+7*k
  names(h)[3:4] <- paste0(c("prior","census"),k)
  panel <- merge(panel,h,by=keys,all.x=TRUE)
}
panel$mean4 <- rowMeans(panel[paste0("prior",1:4)])
panel$change10 <- (panel$census-panel$census1)/10
basic <- Y~prior1+W+change10
expanded <- update(basic,.~.+mean4)
sample_rows <- function(start,end,formula) {
  z <- panel[panel$saturday>=as.Date(start) & panel$saturday<=as.Date(end),]
  z[complete.cases(z[all.vars(formula)]),]
}
spring <- sample_rows("2025-04-19","2025-05-31",basic)
spring4 <- sample_rows("2025-05-10","2025-05-31",expanded)
learn <- sample_rows("2025-01-01","2025-09-27",expanded)
fit_basic <- lm(basic,spring); fit_short <- lm(expanded,spring4); fit <- lm(expanded,learn)
methods <- c("last","basic","rolling4","short","final")
friday <- subset(panel,saturday>=as.Date("2025-10-04") & saturday<=as.Date("2026-06-27") &
                   PROVNUM %in% spring$PROVNUM & complete.cases(W,prior1,change10,mean4))
truth <- friday[c(keys,"Y","gap")]
features <- friday[setdiff(names(friday),c("Y","gap"))]
make_forecasts <- function(f,model=fit) {
  x <- f[c(keys,"W","census","prior1","mean4","change10")]
  x$last <- f$prior1
  x$basic <- as.numeric(predict(fit_basic,f))
  x$rolling4 <- f$mean4
  x$short <- as.numeric(predict(fit_short,f))
  x$final <- as.numeric(predict(model,f))
  x
}
pred <- merge(make_forecasts(features),truth,by=keys)
write_result(pred,"friday_predictions")
ranks <- function(id,score) order(-score,id)
evaluate <- function(p,budgets,method_names=methods) {
  metrics <- list(); lists <- list()
  for (g in split(p,p$saturday)) {
    obs <- g[is.finite(g$gap),]
    for (m in method_names) {
      g$score <- g$W-g[[m]]
      ranking <- g[ranks(g$PROVNUM,g$score),]
      actual <- obs[ranks(obs$PROVNUM,obs$gap),]
      for (k in budgets) {
        pick <- head(ranking,k)
        is_hit <- pick$PROVNUM %in% head(actual$PROVNUM,k)
        metrics[[length(metrics)+1]] <- data.frame(saturday=g$saturday[1],method=m,budget=k,
          eligible=nrow(g),scored=nrow(obs),missing_selected=sum(is.na(pick$Y)),
          hits=sum(is_hit),mae=mean(abs(obs$Y-obs[[m]])),captured_gap=mean(pick$gap,na.rm=TRUE),
          predicted_cutoff_tie=ranking$score[k]==ranking$score[k+1],
          actual_cutoff_tie=actual$gap[k]==actual$gap[k+1])
        if(k==10) lists[[length(lists)+1]] <- data.frame(saturday=g$saturday[1],method=m,rank=seq_len(k),
          PROVNUM=pick$PROVNUM,predicted_gap=pick$score,actual_gap=pick$gap,hit=is_hit)
      }
    }
  }
  list(weekly=do.call(rbind,metrics),lists=do.call(rbind,lists))
}
test <- evaluate(pred,c(5,10,20))
week <- test$weekly
week$quarter <- paste0(format(week$saturday,"%Y"),"Q",(as.integer(format(week$saturday,"%m"))-1)%/%3+1)
write_result(week,"weekly_metrics"); write_result(test$lists,"top10_shortlists")
summarise <- function(d,groups) {
  a <- aggregate(d[c("hits","eligible","scored","missing_selected")],d[groups],sum)
  b <- aggregate(d[c("mae","captured_gap")],d[groups],mean)
  merge(a,b,by=groups)
}
write_result(summarise(week,c("method","budget")),"overall")
write_result(summarise(week,c("quarter","method","budget")),"quarters")
# CR1 facility-clustered covariance. All main model estimates use development rows only.
cluster_table <- function(model,data) {
  X <- model.matrix(model); e <- residuals(model); G <- length(unique(data$PROVNUM))
  n <- nrow(X); p <- ncol(X); bread <- solve(crossprod(X))
  meat <- crossprod(rowsum(X*as.numeric(e),data$PROVNUM))
  V <- (G/(G-1))*((n-1)/(n-p))*bread%*%meat%*%bread
  b <- coef(model); se <- sqrt(diag(V)); c <- qt(.975,G-1)
  data.frame(term=names(b),estimate=unname(b),se=unname(se),lower=unname(b-c*se),upper=unname(b+c*se))
}
write_result(cluster_table(fit,learn),"coefficients")
# Equivalent parameterization: recent deviations and usual level.
learn$last_dev <- learn$prior1-learn$mean4
learn$weekday_dev <- learn$W-learn$mean4
rebased <- lm(Y~mean4+weekday_dev+last_dev+change10,learn)
stopifnot(max(abs(fitted(fit)-fitted(rebased)))<1e-8)
write_result(cluster_table(rebased,learn),"coefficients_rebased")
res <- data.frame(learn[keys],observed=learn$Y,fitted=fitted(fit),residual=residuals(fit),cook=cooks.distance(fit))
write_result(res,"diagnostics")
lag <- res[c(keys,"residual")];lag$saturday <- lag$saturday+7
pairs <- merge(res,lag,by=keys,suffixes=c("","_prior"))
infl <- sort(tapply(res$cook,res$PROVNUM,sum),decreasing=TRUE)
bad <- names(infl)[1]; refit <- lm(expanded,subset(learn,PROVNUM!=bad))
influence <- list()
for(fit_removed in c(FALSE,TRUE)) for(test_removed in c(FALSE,TRUE)){
  pick <- if(test_removed) subset(features,PROVNUM!=bad) else features
  model <- if(fit_removed) refit else fit
  sc <- evaluate(merge(make_forecasts(pick,model),truth,by=keys),10,c("rolling4","final"))
  v <- summarise(sc$weekly,c("method","budget"))
  influence[[length(influence)+1]] <- data.frame(provider=bad,fit_removed,test_removed,v)
}
write_result(do.call(rbind,influence),"influence")
# Uncertainty for paired performance differences across weeks. Circular blocks retain
# short-range dependence. Sensitivity to lengths 2 and 8 supplements length 4.
a <- subset(week,budget==10 & method=="final")
b <- subset(week,budget==10 & method=="rolling4")
pair <- merge(a,b,by="saturday",suffixes=c("_f","_r"))
D <- cbind(mae=pair$mae_f-pair$mae_r,hits=pair$hits_f-pair$hits_r,gap=pair$captured_gap_f-pair$captured_gap_r)
set.seed(564); N <- nrow(D)
boot <- list()
for(L in c(2,4,8)){
  samples <- replicate(4000,{
    starts <- sample.int(N,ceiling(N/L),replace=TRUE)
    idx <- as.vector(vapply(starts,function(s)((s-1+seq_len(L)-1)%%N)+1L,numeric(L)))[seq_len(N)]
    colMeans(D[idx,,drop=FALSE])
  })
  boot[[length(boot)+1]] <- data.frame(block=L,metric=colnames(D),difference=colMeans(D),
             lower=apply(samples,1,quantile,.025),upper=apply(samples,1,quantile,.975))
}
write_result(do.call(rbind,boot),"paired_uncertainty")
# Subgroup accuracy is descriptive. The primary review budget remains statewide.
x <- subset(pred,is.finite(Y))
x$size <- cut(x$census,c(-Inf,50,100,Inf),labels=c("under_50","50_to_under_100","100_plus"),right=FALSE)
x$final_error <- abs(x$Y-x$final);x$rolling_error <- abs(x$Y-x$rolling4)
size <- aggregate(cbind(final_error,rolling_error)~size,x,mean)
size$cases <- as.numeric(table(x$size)[as.character(size$size)])
write_result(size,"census_groups")
example <- subset(daily,PROVNUM=="145000" & saturday==as.Date("2025-04-19") & dow!=5)
write_result(example[c("date","dow","Hrs_RN","MDScensus")],"worked_example")
fitrows <- data.frame(model=c("basic","short","final"),weeks=c(length(unique(spring$saturday)),
         length(unique(spring4$saturday)),length(unique(learn$saturday))),rows=c(nrow(spring),nrow(spring4),nrow(learn)))
write_result(fitrows,"training_samples")
facts <- c(raw=nrow(daily),homes=length(unique(daily$PROVNUM)),zero_census=sum(daily$MDScensus==0),
 zero_rn=sum(daily$Hrs_RN==0),train_homes=length(unique(learn$PROVNUM)),train_rows=nrow(learn),
 eligible=nrow(pred),scored=nrow(x),test_homes=length(unique(x$PROVNUM)),r2=summary(fit)$r.squared,
 sigma=summary(fit)$sigma,res_corr=cor(pairs$residual,pairs$residual_prior),
 max_cook=max(res$cook),negative=sum(x$final<0),wins_hits=sum(D[,"hits"]>0),ties=sum(D[,"hits"]==0),
 wins_mae=sum(D[,"mae"]<0),weekday_history_corr=cor(learn$W,learn$mean4),prior_history_corr=cor(learn$prior1,learn$mean4))
write_result(data.frame(metric=names(facts),value=unname(facts)),"facts")
write_result(learn[c(keys,"W","Y","gap","census","prior1","mean4","change10")],"training_panel")
print(subset(summarise(week,c("method","budget")),budget==10),row.names=FALSE)
# Post-analysis checks. Preserve the original unbounded score as the main result.
floor_pred <- pred
floor_pred$final <- pmax(0,pred$final)
floor_metrics <- evaluate(floor_pred,10,"final")$weekly
write_result(summarise(floor_metrics,c("method","budget")),"zero_floor")
# Matched development rows isolate the added information in the history term.
nohist <- lm(basic,learn)
without_history <- pred
without_history$final <- as.numeric(predict(nohist,without_history))
write_result(summarise(evaluate(without_history,10,"final")$weekly,c("method","budget")),"matched_history_ablation")
