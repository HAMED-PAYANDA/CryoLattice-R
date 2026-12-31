# Dockerfile — Production Container for CryoLattice-R Plumber Inference API
FROM rocker/r-ver:4.6.2

RUN apt-get update && apt-get install -y --no-install-recommends \
    libcurl4-openssl-dev \
    libssl-dev \
    libxml2-dev \
    libgomp1 \
    cmake \
    git \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Restore exact locked R environment first for Docker layer caching
COPY renv.lock renv.lock
COPY .Rprofile .Rprofile
COPY renv/activate.R renv/activate.R
RUN R -e "install.packages('renv', repos = 'https://cloud.r-project.org'); renv::restore(prompt = FALSE)"

# Copy pipeline modules, API router, and test suite
COPY R/ R/
COPY api/ api/
COPY app/ app/
COPY reports/ reports/
COPY tests/ tests/
COPY _targets.R _targets.R

# Run full reproducible pipeline during build (or mount prebuilt models/pins_local at runtime)
# RUN R -e "targets::tar_make()"

EXPOSE 8000
CMD ["R", "-e", "pr <- plumber::pr('api/plumber.R'); pr$run(host = '0.0.0.0', port = 8000)"]