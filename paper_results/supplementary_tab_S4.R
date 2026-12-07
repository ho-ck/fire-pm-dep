library(tidyverse)
library(INLA)

root <- rprojroot::find_root(rprojroot::has_file(".gitignore")) # project root has a .gitignore # nolint

source(file.path(root, "src/transported_pm_inla", "data_prep.R"))
source(file.path(root, "src/transported_pm_inla", "model_summary.R"))
source(file.path(root, "src/transported_pm_inla", "attributable_pm.R"))

# Load model
model <- readRDS(
    "/work/scratch-pw5/cho00/data/spatial/transported_pm_inla/inla_model_hu.rds"
)

# Load data
data <- load_data_and_wrangle(
    "/work/scratch-pw5/cho00/data/spatial/fire_pm_dep_paper_data/transported_GFED_emissions_incl_global_2000_2023/",    # nolint
    years_sel = 2000 : 2023
)

# Get transformed regression coefs (predictors were standardised)
coef_df <- get_transformed_inla_coefs(model, data)

# Get cleaned names of distance bins
coef_df <- coef_df |> 
    mutate(
        distance_bin = case_when(  # column for dist bin
            str_detect(term, "_\\d+_\\d+km") ~ str_extract(term, "\\d+_\\d+km"),
            TRUE ~ NA_character_
        ),
    ) |> 
    mutate( # Clean distance bin names
        distance_bin = case_when(
            TRUE ~ str_replace_all(distance_bin, "_", "-")
        )
    )

# Correct order of bins for coef dataframe
ordered_bins <- c(
    "0-20km", "20-100km", "100-200km", "200-350km",
    "350-500km", "500-750km", "750-1000km",
    "1000-1500km", "1500-2000km"
)

# Set factor levels for ordering distance bins
coef_df$distance_bin <- factor(
    coef_df$distance_bin,
    levels = ordered_bins
)

# Write CSV of model coefs
write_csv(
    coef_df |> 
        select(term, estimate, conf.low, conf.high, distance_bin) |> 
        rename(
            Term = term,
            Posterior_mean = estimate,
            CrI_95_lower = conf.low,
            CrI_95_upper = conf.high,
            Distance_bin = distance_bin
        ),
    file = file.path(root, "paper_results/tables/supplementary_tab_S4.csv")
)