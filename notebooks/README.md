# MICrONS × FNN Notebooks

This folder contains Jupyter notebooks that evaluate the **Foundation Neural Network (FNN)** against the **MICRONS** two-photon dataset using the MICrONS NDA v8 DataJoint schema.

---

## 01_fnn_microns_correlation_reliability.ipynb

**What this notebook does**

Evaluates how well the **FNN** predicts neural activity recorded in **MICRONS** for `session = 8`, `scan_idx = 5`. It:
1) intersects neuron IDs between the FNN model and the MICRONS NDA database,  
2) samples trials and neurons,  
3) extracts the exact stimulus frames shown in vivo,  
4) runs **in-silico** predictions with the FNN model,  
5) concatenates predicted vs. recorded traces per neuron and computes **Pearson correlation**, and  
6) visualizes performance (correlation histogram, best/worst example neurons) and the relationship between **Oracle reliability** and correlation.

**Open the notebook:**  
➡️ [`01_fnn_microns_correlation_reliability.ipynb`](./01_fnn_microns_correlation_reliability.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL instance accessible via **DataJoint**.
  - The notebook configures:
    - `dj.config['database.host'] = 'database'`
    - `dj.config['database.user'] = 'root'`
    - `dj.config['database.password'] = 'microns123'`
  - Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package exposing `microns.scan(session, scan_idx)` to load a pretrained model and the neuron IDs (`unit_id`) for the selected scan.
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `tqdm`, `scipy`, `fnn`.

**MICRONS tables used**
- `ScanUnit` — list of units (`unit_id`) for the scan (used to intersect with model units)
- `Trial` — per-trial `start_idx`/`end_idx` defining frame windows
- `Stimulus` — the stimulus movie shown during the scan (`[H, W, F]`)
- `Fluorescence` — recorded fluorescence traces per unit (ground truth)
- `Oracle` — repeat-based reliability (jackknife correlation), used as a covariate

**Workflow (high level)**
1. Load FNN + neuron list for the scan; intersect with `ScanUnit` and sample neurons.  
2. Sample trials; slice `Stimulus.movie` by `Trial.start_idx:end_idx`; transpose to `[T, H, W]`.  
3. Predict with `model.predict(stimuli=...)`; extract matching `Fluorescence.trace`; align by `unit_id`.  
4. Concatenate segments per neuron; compute **Pearson’s r** (NaN-safe) → `our_correlation`.  
5. Plot correlation histogram; best/worst neuron overlays (z-scored) with an example stimulus frame; **Oracle vs. correlation** scatter.

**Outputs**
- **DataFrames**
  - `results_df` — per-trial, per-neuron segments (`unit_id`, `real_trace`, `predicted_trace`, `stimulus_snippet`)
  - `neuron_analysis` — per-neuron concatenated traces + `our_correlation`
  - `final_analysis_df` — merge of `neuron_analysis` with `Oracle`
- **Figures**
  - Correlation histogram
  - Best/Worst neuron overlays (z-scored) with a representative stimulus frame
  - Oracle reliability vs. correlation scatter

**Parameters you can change**
- `session`, `scan_idx` — which scan to analyze  
- `num_trials_to_analyze`, `num_neurons_to_analyze` — sampling sizes  
- `dj.config[...]` — database host/user/password

> Sampling is random. For exact reproducibility, set a random seed in the code cell before sampling.


## 02_fnn_microns_repeats_ccnorm_showdown.ipynb

**What this notebook does**

Compares the **FNN** model to a **dummy (random) baseline** on a **repeated stimulus condition** from MICRONS `session = 8`, `scan_idx = 5`. For a set of neurons, it:
1) finds the most-repeated condition via `Trial.condition_hash`,  
2) collects all repeats of that clip and computes per-neuron **CC_max** (reliability upper bound),  
3) runs **FNN predictions** on the clip and computes **CC_abs** (corr. with the average real response),  
4) generates a **dummy** prediction (Gaussian noise) as a baseline,  
5) normalizes both via **CC_norm = CC_abs / CC_max**,  
6) visualizes model vs. dummy performance, reliability effects, and overall means.

**Open the notebook:**  
➡️ [`02_fnn_microns_repeats_ccnorm_showdown.ipynb`](./02_fnn_microns_repeats_ccnorm_showdown.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `tqdm`, `scipy`, `seaborn`, and `fnn`.

**MICRONS tables used**
- `Trial` — repeat grouping via `condition_hash`, plus `start_idx`, `end_idx`, `trial_idx`
- `Stimulus` — the stimulus movie (`[H, W, F]`) to extract the repeated clip
- `ScanUnit` — list of units (`unit_id`) to intersect with the model’s units
- `Fluorescence` — real per-unit traces used to compute averages/reliability

**Metrics implemented**
- **CC_abs**: Pearson correlation between **predicted trace** and the **average real trace** across repeats  
- **CC_max**: reliability (noise ceiling) computed from variance across repeats  
- **CC_norm**: **CC_abs / CC_max** (normalized accuracy)

**Workflow (high level)**
1. Load FNN + model neuron IDs; intersect with `ScanUnit`; sample up to `num_neurons`.  
2. Identify the **most-repeated** condition (`condition_hash`) and collect all its trials.  
3. Slice the repeated clip from `Stimulus.movie`; run `model.predict(stimuli=clip)` once.  
4. For each neuron: gather real traces across repeats → compute `avg_real_trace`, **CC_max**; compute model **CC_abs** and **CC_norm**; generate dummy noise and compute its **CC_abs/CC_norm** too.  
5. Produce visualizations:
   - **Scatter:** Real vs. Dummy **CC_norm** (hue = **CC_max**)  
   - **Split violin:** CC_norm distributions by reliability bin  
   - **Cumulative means:** running average CC_norm sorted by **CC_max**  
   - **Bars:** overall mean **CC_norm** and mean raw **CC_abs** (model vs. dummy)

**Outputs**
- **DataFrame `results_df`** with columns:  
  `unit_id`, `cc_max`, `real_cc_abs`, `dummy_cc_abs`, `real_cc_norm`, `dummy_cc_norm`, plus a `reliability_bin` for plots
- **Figures**: the four plots listed above

**Parameters you can change**
- `session`, `scan_idx`, `num_neurons`
- Database credentials in the config block

> Notes: The dummy baseline is random noise (new each run). Sampling and randomization can affect exact numbers; set a seed if you want reproducibility.


## 03_fnn_microns_spikes_ccnorm_baselines.ipynb

**What this notebook does**

“Gold standard” evaluation on **deconvolved spikes** (not fluorescence). It compares the **FNN** model against three baselines on repeated stimuli from MICRONS `session = 8`, `scan_idx = 5`:
1) **Linear Regression (Pixels→Spikes)** with **RidgeCV** auto-tuned regularization (features = PCA of pixels),  
2) **Mean Response** baseline (predict the across-repeat mean),  
3) **Dummy** baseline (Gaussian noise).

Metrics are computed per neuron and **noise-normalized**:
- **CC_abs**: correlation of predicted trace with the **average real trace** across repeats  
- **CC_max**: reliability/noise ceiling from repeat variance  
- **CC_norm = CC_abs / CC_max**: normalized accuracy

**Open the notebook:**  
➡️ [`03_fnn_microns_spikes_ccnorm_baselines.ipynb`](./03_fnn_microns_spikes_ccnorm_baselines.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `scikit-learn`, `joblib`, `fnn`.

**MICRONS tables used**
- `Activity` — deconvolved spike-rate traces per unit (target for evaluation)  
- `Trial` — repeated condition grouping via `condition_hash`, plus `start_idx`/`end_idx`  
- `Stimulus` — the stimulus movie (`[H, W, F]`) to extract repeated clips  
- `ScanUnit` — unit list (`unit_id`) intersected with FNN model units

**Key features (production-quality)**
- **Reproducibility:** fixed RNG seed (`np.random.seed(42)`)  
- **Generalized analysis:** evaluates the **top N repeated stimuli** (default 5)  
- **Auto-tuned baseline:** **RidgeCV** finds best alpha; even/odd repeat split for train/test  
- **Feature reduction:** **PCA** on pixels (configurable components)  
- **Parallelism:** per-neuron processing via **joblib.Parallel** across all cores  
- **Instrumentation:** structured logging, zero-variance diagnostics

**Workflow (high level)**
1. Load FNN + intersect `unit_id` with `ScanUnit`; select neurons.  
2. Find the **top K** repeated stimuli by `Trial.condition_hash`.  
3. For each stimulus:
   - Slice the clip from `Stimulus.movie`; run `FNN.predict(stimuli=clip)`  
   - Build stimulus features: flatten pixels → PCA  
   - For each neuron: gather all repeat traces from `Activity`, compute **CC_max**, **avg real trace**, and then:  
     - **FNN**: CC_abs → CC_norm  
     - **Linear Regression (RidgeCV)**: train on even repeats, test on odd repeats (CC_norm)  
     - **Mean Response** & **Dummy** baselines (CC_norm)
4. Aggregate per-stimulus results → mean per neuron; filter by reliability; visualize.

**Outputs**
- **DataFrames**
  - `full_results_df` — per-stimulus, per-neuron metrics  
  - `final_results_df` — per-neuron averages across stimuli (includes `cc_max`, `fnn_cc_norm`, `Linear Regression`, `mean_response_cc_norm`, `dummy_cc_norm`)
- **Figures**
  1) **Scatter:** FNN vs Dummy **CC_norm** (colored by **CC_max**)  
  2) **Grouped violin:** CC_norm distributions by reliability bin for all models  
  3) **Cumulative means:** running average CC_norm sorted by **CC_max** (impact of low-reliability neurons)  
  4) **Bar chart:** overall mean **CC_norm** by model (and zero-variance/NaN diagnostics in logs)

**Parameters you can change**
- `session`, `scan_idx` — scan selection  
- `num_neurons_to_analyze` — number of units to evaluate  
- `num_stimuli_to_test` — how many repeated conditions to include  
- `PCA_COMPONENTS` — number of PCA components for the linear baseline  
- Database credentials in the config block

> Notes: The dummy baseline uses fresh random noise each run. Set seeds if you need full reproducibility. Visuals clip CC_norm to [-1, 1] for readability.


## 04_fnn_microns_ccnorm_normalization_oracle.ipynb

**What this notebook does**

Shows how **noise normalization** changes model evaluation. For MICRONS `session = 8`, `scan_idx = 5`, it:
1) finds a **heavily repeated** stimulus via `Trial.condition_hash`,  
2) runs **FNN** predictions on that repeated clip,  
3) computes per-neuron **CC_abs** (raw correlation vs. the across-repeat average), **CC_max** (reliability / noise ceiling), and **CC_norm = CC_abs / CC_max**,  
4) visualizes how normalization reshapes scores (scatter + side-by-side histograms),  
5) highlights an **example neuron** where normalization makes a big difference,  
6) merges with the **official MICRONS Oracle** table and plots **official reliability vs. CC_norm**.

**Open the notebook:**  
➡️ [`04_fnn_microns_ccnorm_normalization_oracle.ipynb`](./04_fnn_microns_ccnorm_normalization_oracle.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `fnn`.

**MICRONS tables used**
- `Trial` — repeated condition grouping via `condition_hash`, plus `start_idx`/`end_idx`  
- `Stimulus` — the movie (`[H, W, F]`) used to extract the repeated clip  
- `ScanUnit` — list of units (`unit_id`) intersected with model units  
- `Fluorescence` — ground-truth traces used for correlations  
- `Oracle` — official reliability (`pearson`) merged for the final scatter

**Metrics implemented**
- **CC_abs**: correlation of model prediction with the **average** real trace across repeats  
- **CC_max**: reliability / noise ceiling derived from repeat variance  
- **CC_norm**: **CC_abs / CC_max** (noise-normalized accuracy)

**Workflow (high level)**
1. Load FNN + model unit IDs; intersect with `ScanUnit`; sample up to `num_neurons_to_analyze`.  
2. Identify the **most repeated** stimulus (`condition_hash`) and collect its trials.  
3. Slice the clip from `Stimulus.movie` and run `model.predict(stimuli=clip)`.  
4. For each neuron, assemble all repeat traces → compute **avg real**, **CC_abs**, **CC_max**, **CC_norm**.  
5. Visualize:
   - **Scatter:** CC_abs vs. CC_norm (identity line)  
   - **Histograms:** distributions of CC_abs and CC_norm  
   - **Example neuron:** all repeats, average real, and prediction overlay  
   - **Official Oracle vs. CC_norm**: merge with `nda.Oracle` for a reliability-accuracy view

**Outputs**
- **`results_df`** (per-neuron): `unit_id`, `cc_abs`, `cc_max`, `cc_norm`, plus traces for the example plot  
- **`final_df`** (merged): adds `official_oracle_score` from `nda.Oracle` for the last scatter
- **Figures**: CC_abs vs CC_norm scatter, two histograms, example neuron overlay, Oracle vs CC_norm scatter

**Parameters you can change**
- `session`, `scan_idx`, `num_neurons_to_analyze`  
- Database credentials in the config block

> Notes:  
> • CC_norm can exceed 1 slightly due to estimation noise.  
> • This notebook evaluates **fluorescence** (not deconvolved spikes).  
> • Sampling of neurons is random; set a seed if you want reproducibility.


## 05_fnn_microns_repeats_ccnorm_from_scratch.ipynb

**What this notebook does**

Recomputes **noise-normalized accuracy from scratch** on a **heavily repeated stimulus** in MICRONS `session = 8`, `scan_idx = 5`. It:
1) finds a stimulus with many repeats using `Trial.condition_hash`,  
2) runs **FNN** predictions on that exact clip,  
3) computes per-neuron **CC_abs** (raw corr. vs. across-repeat average),  
4) computes **CC_max (Oracle)** via **leave-one-out** across repeats (no table lookups),  
5) derives **CC_norm = CC_abs / CC_max**,  
6) visualizes distributions and an example neuron, and  
7) relates raw performance to the **computed** reliability (not the official Oracle table).

**Open the notebook:**  
➡️ [`05_fnn_microns_repeats_ccnorm_from_scratch.ipynb`](./05_fnn_microns_repeats_ccnorm_from_scratch.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `fnn`.

**MICRONS tables used**
- `Trial` — repeat grouping via `condition_hash` + `start_idx`/`end_idx`  
- `Stimulus` — full movie (`[H, W, F]`) used to extract the repeated clip  
- `ScanUnit` — unit list (`unit_id`) for intersection with model units  
- `Fluorescence` — per-unit traces used for CC computations

**Metrics implemented**
- **CC_abs**: Pearson correlation between **FNN prediction** and **across-repeat average** real trace  
- **CC_max**: reliability/noise ceiling computed **from the repeats** via leave-one-out  
- **CC_norm**: **CC_abs / CC_max** (noise-normalized accuracy)

**Workflow (high level)**
1. Load FNN + intersect model `unit_id` with `ScanUnit`.  
2. Identify a **highly repeated** stimulus (`condition_hash` with >5 repeats).  
3. Slice the clip from `Stimulus.movie` and run `model.predict(stimuli=clip)`.  
4. For each neuron:
   - collect all repeat traces, align lengths,  
   - compute **CC_abs**, **CC_max** (leave-one-out), and **CC_norm**.  
5. Visualize:
   - **Histograms:** raw vs. normalized distributions  
   - **Scatter:** our Oracle (CC_max) vs our raw correlation  
   - **Example neuron:** overlay all repeats, the average, and the prediction

**Outputs**
- **`final_analysis_df`** (per-neuron): `unit_id`, `our_correlation` (CC_abs), `oracle_score` (CC_max), `CCnorm`, plus example `real_trace` and `predicted_trace` for plotting
- **Figures:** histograms (CC_abs, CC_norm), scatter (reliability vs raw), best/worst neuron overlays

**Parameters you can change**
- `session`, `scan_idx`  
- Repeat threshold (`> 5` by default)  
- Number of neurons (uses all common units by default)  
- Database credentials in the config block

> Notes: This notebook **computes** CC_max from repeats and does **not** use the official `nda.Oracle` table. CC_norm is clipped for plotting to keep axes readable.


## 06_fnn_microns_repeats_linear_vs_fnn_ccnorm.ipynb

**What this notebook does**

Head-to-head comparison of **FNN** vs a **Linear (PCA → LinearRegression)** baseline and a **Dummy** model on a **repeated stimulus** from MICRONS `session = 8`, `scan_idx = 5`. For each neuron it:
1) finds the most-repeated condition via `Trial.condition_hash`,  
2) runs **FNN** predictions on that exact clip,  
3) builds a **linear baseline**: flatten pixels → **PCA (n=50)** → **LinearRegression**,  
4) splits repeats into **train/test** (80/20), trains the linear model on the train-average and evaluates **all models on the test-average**,  
5) computes **CC_abs**, **CC_max** (reliability), and **CC_norm = CC_abs / CC_max**,  
6) visualizes FNN vs Linear (scatter), distributions by reliability (violin), cumulative means, and overall bar charts for **normalized** and **raw** correlations.

**Open the notebook:**  
➡️ [`06_fnn_microns_repeats_linear_vs_fnn_ccnorm.ipynb`](./06_fnn_microns_repeats_linear_vs_fnn_ccnorm.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `scikit-learn`, `fnn`.

**MICRONS tables used**
- `Trial` — repeated condition grouping via `condition_hash`, with `start_idx`/`end_idx`  
- `Stimulus` — full movie (`[H, W, F]`) to extract the repeated clip  
- `ScanUnit` — unit list (`unit_id`) intersected with model units  
- `Fluorescence` — per-unit traces (targets) used for metrics

**Metrics implemented**
- **CC_abs**: correlation of model prediction with the **test-set average** real trace  
- **CC_max**: reliability / noise ceiling from all repeats  
- **CC_norm**: **CC_abs / CC_max** (noise-normalized accuracy)

**Workflow (high level)**
1. Load FNN + intersect `unit_id` with `ScanUnit`; sample up to `num_neurons`.  
2. Identify the most-repeated stimulus; slice its clip from `Stimulus.movie`.  
3. **FNN:** predict on the clip.  
4. **Linear baseline:** stimulus frames → flatten → **PCA (50 comps)** → **LinearRegression**; train on train-average real trace, evaluate on test-average.  
5. **Dummy:** Gaussian noise baseline (evaluated on test-average).  
6. Compute **CC_abs/CC_norm** for all models; bin neurons by **CC_max** for plots.  
7. Visualize: FNN vs Linear CC_norm scatter (with y=x), split violin by reliability, cumulative means, bars for mean CC_norm and mean CC_abs.

**Outputs**
- **`results_df`** per neuron:  
  `unit_id`, `cc_max`, `real_cc_abs`, `linear_cc_abs`, `dummy_cc_abs`, `real_cc_norm`, `linear_cc_norm`, `dummy_cc_norm`, `reliability_bin`
- **Figures**: FNN vs Linear scatter, split violin by reliability, cumulative averages, overall bars (normalized and raw)

**Parameters you can change**
- `session`, `scan_idx`, `num_neurons`  
- PCA size (`n_components_pca`)  
- Train/test split (`train_test_split`, default 80/20)  
- Database credentials in the config block

> Notes:  
> • RNG is fixed (`np.random.seed(42)`) for reproducible neuron sampling and dummy noise.  
> • This notebook evaluates **fluorescence** signals.  
> • Axes are set to equal scale on the scatter for an honest comparison.


## 07_fnn_microns_single_neuron_trial_overlay.ipynb

**What this notebook does**

For a **single neuron and trial**, it overlays the **FNN** model’s predicted response and the **actual fluorescence trace** from MICRONS `session = 8`, `scan_idx = 5`, after **min–max normalization (0–1)** so the shapes can be compared directly. Steps:
1) fetch trial window (`start_idx:end_idx`) and slice both the neuron’s fluorescence trace and the stimulus movie,  
2) run `FNN.predict(stimuli=clip)` for that exact trial window,  
3) extract the predicted trace for the target `unit_id`,  
4) normalize both traces to [0, 1] and **plot them together** over time (assumed 30 FPS).

**Open the notebook:**  
➡️ [`07_fnn_microns_single_neuron_trial_overlay.ipynb`](./07_fnn_microns_single_neuron_trial_overlay.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `fnn`.

**MICRONS tables used**
- `Trial` — provides `start_idx`/`end_idx` for the target `trial_idx`  
- `Fluorescence` — neuron’s full trace (then sliced to the trial window)  
- `Stimulus` — full movie (sliced to the same window)  
- `ScanUnit` — used in the join to associate traces with `unit_id`

**Workflow (high level)**
1. Select `(session, scan_idx, unit_id, trial_idx)`.  
2. Fetch full fluorescence trace and full stimulus movie; fetch trial window from `Trial`.  
3. Slice both to the trial window; transpose movie to `[T, H, W]`.  
4. Load FNN → `predict(stimuli=clip)` → extract the neuron’s predicted trace by `unit_id`.  
5. **Min–max normalize** both traces to [0, 1].  
6. Plot the overlay (time axis assumes **30 FPS**).

**Outputs**
- One **overlay figure**: normalized predicted vs. normalized actual trace, per-trial.

**Parameters you can change**
- `session`, `scan_idx`, `unit_id`, `trial_idx`  
- Database credentials in the config block

> Notes:  
> • Time axis assumes **30 FPS** (`np.arange(len(trace)) / 30.0`).  
> • If the neuron ID isn’t present in the model output, the predicted trace is filled with NaNs.  
> • This notebook uses **fluorescence** (not deconvolved spikes).


## 08_fnn_microns_heldout_generalization_linear_vs_fnn.ipynb

**What this notebook does**

Tests **held-out stimulus generalization**: compare **FNN** vs a **Linear (PCA→LinearRegression)** baseline and a **Dummy** model on MICRONS `session = 8`, `scan_idx = 5`. The **test set** is the single most-repeated stimulus; the **training set** for the linear model is **all other stimuli**. For each neuron it:
1) splits trials by `condition_hash` into **TRAIN** (all but the most repeated) and **TEST** (the most-repeated),  
2) runs **FNN** predictions on the **held-out TEST** clip,  
3) builds a fast linear baseline: concatenate all TRAIN frames → **PCA (n=50)** → **LinearRegression**,  
4) evaluates **FNN / Linear / Dummy** on the **TEST** clip’s average response,  
5) computes **CC_abs**, **CC_max** (reliability on TEST repeats), and **CC_norm = CC_abs / CC_max**,  
6) visualizes FNN vs Linear (scatter), distributions by reliability (violin), cumulative means, and overall bars for both **normalized** and **raw** correlations.

**Open the notebook:**  
➡️ [`08_fnn_microns_heldout_generalization_linear_vs_fnn.ipynb`](./08_fnn_microns_heldout_generalization_linear_vs_fnn.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `scikit-learn`, `fnn`.

**MICRONS tables used**
- `Trial` — split by `condition_hash`; also provides `start_idx`/`end_idx`  
- `Stimulus` — full movie (`[H, W, F]`) to extract TRAIN and TEST segments  
- `ScanUnit` — unit list (`unit_id`) intersected with model outputs  
- `Fluorescence` — per-unit traces (targets)

**Metrics implemented**
- **CC_abs**: correlation of model prediction with the **TEST average** real trace  
- **CC_max**: reliability / noise ceiling computed from **TEST repeats**  
- **CC_norm**: **CC_abs / CC_max** (noise-normalized accuracy)

**Workflow (high level)**
1. Load FNN + intersect `unit_id` with `ScanUnit`; sample up to `num_neurons`.  
2. Find the **most-repeated** `condition_hash` → that becomes **TEST**; everything else is **TRAIN**.  
3. Build **TRAIN matrices**: stack all TRAIN clips (flatten frames) → **PCA** once (n=50).  
4. Prepare the **TEST** clip; run **FNN.predict**; transform TEST via **PCA**.  
5. For each neuron:  
   - assemble TEST repeats → average for evaluation; compute **CC_max** from TEST repeats,  
   - **FNN**: CC_abs/CC_norm on TEST,  
   - **Linear**: fit LinearRegression on PCA(TRAIN) to neuron’s TRAIN frames; predict on PCA(TEST) → CC_abs/CC_norm,  
   - **Dummy**: Gaussian noise baseline → CC_abs/CC_norm.  
6. Visualize:  
   - **Scatter:** FNN vs Linear **CC_norm** (y=x, equal axes, hue=CC_max)  
   - **Violin:** CC_norm by reliability bin and model  
   - **Cumulative means:** running average CC_norm sorted by CC_max  
   - **Bars:** overall mean **CC_norm** and **CC_abs**

**Outputs**
- **`results_df`** per neuron:  
  `unit_id`, `cc_max`, `real_cc_abs`, `linear_cc_abs`, `dummy_cc_abs`, `real_cc_norm`, `linear_cc_norm`, `dummy_cc_norm`, `reliability_bin`
- **Figures**: FNN vs Linear scatter, violin by reliability, cumulative means, overall bars (normalized & raw)

**Parameters you can change**
- `session`, `scan_idx`, `num_neurons`  
- PCA size (`n_components_pca = 50`)  
- Database credentials in the config block

> Notes:  
> • RNG is fixed (`np.random.seed(42)`) for reproducible neuron sampling and dummy noise.  
> • PCA is fit **only on TRAIN**; TEST is transformed with the same PCA.  
> • This notebook evaluates **fluorescence** signals.  


## 09_fnn_microns_random_trials_ccnorm_vs_oracle.ipynb

**What this notebook does**

Evaluates FNN predictions across a **random subset of trials** (preferentially `type='Clip'`) for MICRONS `session = 8`, `scan_idx = 5`. For each neuron, it:
1) samples up to `num_trials_to_analyze` trials,  
2) predicts responses to each trial’s frames with **FNN**,  
3) concatenates real vs predicted traces **across trials**,  
4) computes **raw Pearson correlation** per neuron,  
5) merges with **official Oracle** (`nda.Oracle.pearson`) and computes **CCnorm = raw / oracle**,  
6) visualizes distributions, reliability vs accuracy, and best/worst neuron overlays (with a representative stimulus frame).

**Open the notebook:**  
➡️ [`09_fnn_microns_random_trials_ccnorm_vs_oracle.ipynb`](./09_fnn_microns_random_trials_ccnorm_vs_oracle.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** package (`from fnn import microns` → `microns.scan(session, scan_idx)`)
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `fnn`.

**MICRONS tables used**
- `ScanUnit` — unit list (`unit_id`) intersected with the model  
- `Trial` — trial windows (`start_idx`/`end_idx`) and optional filter `type='Clip'`  
- `Stimulus` — full movie (`[H, W, F]`) for slicing each trial’s frames  
- `Fluorescence` — ground-truth traces per unit  
- `Oracle` — official reliability (`pearson`) used to compute **CCnorm**

**Metrics**
- **Raw correlation**: Pearson r between concatenated predicted vs concatenated real traces (per neuron)  
- **CCnorm**: `raw / Oracle.pearson` (noise-normalized accuracy)

**Workflow (high level)**
1. Load FNN (`microns.scan`) and intersect its `unit_id`s with `ScanUnit`.  
2. Pull trials (`type='Clip'` if available; otherwise all), sample `num_trials_to_analyze`.  
3. For each trial: slice frames from `Stimulus.movie` → run `model.predict`.  
4. For each selected neuron: slice the matching `Fluorescence` segment, collect pairs, then **concatenate across trials**.  
5. Compute **raw Pearson** per neuron; **left-join** with `Oracle` to get `pearson`; compute **CCnorm**.  
6. Visualize:  
   - Histograms: raw vs CCnorm distributions  
   - Regression: Oracle (x) vs raw correlation (y)  
   - Best/Worst neurons (z-scored overlays) + a representative stimulus frame

**Outputs**
- **`final_analysis_df`** per neuron: `unit_id`, `real_trace`, `predicted_trace`, `our_correlation` (raw), `pearson` (oracle), `CCnorm`, `stimulus_snippet`  
- **Figures**: two histograms, a reliability vs raw scatter, and best/worst overlays

**Parameters you can change**
- `session`, `scan_idx`  
- `num_trials_to_analyze`, `num_neurons_to_analyze`  
- Trial filter (`type='Clip'` → falls back to all trials)  
- Database credentials in the config block

> Notes:  
> • The time axis in overlays assumes **30 FPS**.  
> • Random sampling is used (no fixed seed in this notebook).  
> • `CCnorm` is clipped to `[-1, 2]` for display.


## 10_fnn_microns_repeats_ccnorm_with_autoinstall.ipynb

**What this notebook does**

Repeated-stimulus evaluation of **FNN** on MICRONS `session = 8`, `scan_idx = 5`, with an **auto-install** step for the `fnn` package (installs from GitHub if missing). For each neuron it:
1) finds the most-repeated `condition_hash` and slices that movie clip,  
2) runs **FNN** predictions on that clip,  
3) aggregates all repeats of the real fluorescence trace,  
4) computes **CC_abs** (raw correlation to the repeat-average), **CC_max** (Oracle / noise ceiling from repeats), and **CC_norm = CC_abs / CC_max**,  
5) visualizes CC_abs vs CC_norm, histograms for both, and a worked example neuron with individual repeats, mean response, and prediction.

**Open the notebook:**  
➡️ [`10_fnn_microns_repeats_ccnorm_with_autoinstall.ipynb`](./10_fnn_microns_repeats_ccnorm_with_autoinstall.ipynb)

**Inputs & prerequisites**
- **Database:** Local **MICRONS NDA v8** MySQL via **DataJoint**  
  Configured in the code:
  - `dj.config['database.host'] = 'database'`  
  - `dj.config['database.user'] = 'root'`  
  - `dj.config['database.password'] = 'microns123'`  
  Virtual module: `nda = dj.create_virtual_module('microns_phase3_nda', 'microns_phase3_nda')`
- **Model:** **FNN** (`from fnn import microns` → `microns.scan(session, scan_idx)`)  
  The first cell **auto-installs** `fnn` from GitHub if it’s not already available.
- **Python packages:** `datajoint`, `numpy`, `pandas`, `matplotlib`, `seaborn`, `tqdm`, `scipy`, `fnn`.

**MICRONS tables used**
- `Trial` — repeat grouping via `condition_hash`, with `start_idx`/`end_idx`  
- `Stimulus` — full movie (`[H, W, F]`) to extract the repeated clip  
- `ScanUnit` — unit list (`unit_id`) intersected with model outputs  
- `Fluorescence` — per-unit traces (targets for metrics)

**Metrics**
- **CC_abs** — correlation of the model prediction with the **repeat-average** real trace  
- **CC_max** — reliability / noise ceiling from repeats  
- **CC_norm** — noise-normalized accuracy, `CC_abs / CC_max`

**Workflow (high level)**
1. Auto-install `fnn` (only if missing).  
2. Load FNN and intersect `unit_id`s with `ScanUnit`; sample up to `num_neurons_to_analyze`.  
3. Identify the most-repeated stimulus; slice its frames from `Stimulus.movie`.  
4. Run `model.predict(stimuli=clip)`; for each neuron, gather all matching real trace snippets across repeats.  
5. Compute **CC_abs**, **CC_max**, **CC_norm**.  
6. Visualize:
   - **Scatter:** CC_abs vs CC_norm (y=x reference, equal axes)  
   - **Histograms:** distributions of CC_abs and CC_norm  
   - **Example neuron:** all repeats (gray), mean real (black), prediction (crimson)

**Outputs**
- **`results_df`** per neuron:  
  `unit_id`, `cc_abs`, `cc_max`, `cc_norm`, `avg_real_trace`, `predicted_trace`, `all_real_traces`  
- **Figures**: scatter (CC_abs vs CC_norm), two histograms, example-neuron overlay

**Parameters you can change**
- `session`, `scan_idx`, `num_neurons_to_analyze`  
- Database credentials in the config block

> Notes:  
> • This notebook evaluates **fluorescence** signals.  
> • The auto-install requires internet access; if your environment is offline, install `fnn` ahead of time.

