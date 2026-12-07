# Utility functions for constructing a PCA-based deprivation index. Allows
# estimation of probabilistic PCA, using pcaMethods package.
# Date created: 19/12/2025

# --- Compute PCA (classical SVD or probabilistic PCA) -------------------------
# Returns a list with augmented data and the pcaMethods::pca object
compute_pca <- function(df, se_indicators, n_pcs,
                        method = c("svd", "ppca"),
                        scale = TRUE, centre = TRUE,
                        seed = 42, 
                        positive_vars = NULL, negative_vars = NULL) {

    # Ensure 'method' is one of "svd", "ppca"
    method <- match.arg(method)

    # Row filtering: ppca allows partially missing data, svd does not
    df_pca <- df %>%
        {
            if (method == "svd") {
                filter(., if_all(se_indicators, ~ !is.na(.))) # all non-NA
            } else {
                filter(., if_any(se_indicators, ~ !is.na(.))) # any non-NA
            }
        }

    # Prepare data matrix (scale + centre)
    X <- df_pca %>%
        select(all_of(se_indicators)) 
    if (centre) {
        X <- X %>% mutate(across(everything(), ~ .x - mean(.x, na.rm = TRUE)))
    }
    if (scale) {
        X <- X %>% mutate(across(everything(), ~ .x / sd(.x, na.rm = TRUE)))
    }
    X <- X %>% as.matrix()

    # Fit PCA
    pca <- if (method == "svd") {
        pcaMethods::svdPca(X, nPcs = n_pcs)
    } else {
        pcaMethods::ppca(X, nPcs = n_pcs, seed = seed)
    }

    # Flip PC1 as necessary so that it represents increasing deprivation
    # (ppca sometimes returns negative of deprivation)
    if (!is.null(positive_vars) && !is.null(negative_vars)) {
        
        loadings_pc1 <- pca@loadings[, 1]

        # Expect stunting & child dep to load positively, GDP, edu, san negative
        if (mean(loadings_pc1[positive_vars]) <
            mean(loadings_pc1[negative_vars])) {

            logging("Flipping PC1 so higher = more deprivation")

            pca@scores[, 1]   <- -pca@scores[, 1]
            pca@loadings[, 1] <- -pca@loadings[, 1]
        }
    }

    # Bind PCA scores back onto data
    df_pca <- bind_cols(
        df_pca,
        as_tibble(pca@scores, .name_repair = ~ paste0("PC", 1:n_pcs))
    )

    list(data = df_pca, pca  = pca)
}


# --- Helper to write out PCA results (loadings + var explained) ---------------
save_pca_res <- function(pca, method, n_pcs, out_dir) {
    # Loadings
    pc_loadings             <- as.data.frame(pca@loadings)
    colnames(pc_loadings)   <- paste0("PC", seq_len(ncol(pc_loadings)))
    pc_loadings             <- rownames_to_column(pc_loadings, "Variable")

    readr::write_csv(
        pc_loadings,
        file.path(out_dir, paste0(method, "_loadings_", n_pcs, ".csv"))
    )

    # Proportion of variance explained
    # Cumulative R2 is available from pcaMethods::pca; derive per-PC R2 from it
    r2_cum      <- as.numeric(pca@R2cum)
    r2          <- diff(c(0, r2_cum))
    pc_names    <- paste0("PC", seq_along(r2))
    var_expl    <- dplyr::bind_rows(                                          
        tibble::as_tibble_row(setNames(r2, pc_names)),
        tibble::as_tibble_row(setNames(r2_cum, pc_names))
    ) %>% 
        mutate(Metric = c("Proportion of Variance", 
                          "Cumulative Proportion")) %>% 
        relocate(Metric)
    
    write_csv(
        var_expl,
        file.path(out_dir, paste0(method, "_var_explained_", n_pcs, ".csv"))
    )
}

