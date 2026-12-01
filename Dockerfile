# builder ================
FROM ubuntu:26.04 AS builder

WORKDIR /roam

ARG UBUNTU_MIRROR=http://azure.archive.ubuntu.com/ubuntu/
RUN sed -i "s|http://archive.ubuntu.com/ubuntu/|${UBUNTU_MIRROR}|; s|http://security.ubuntu.com/ubuntu/|${UBUNTU_MIRROR}|" /etc/apt/sources.list.d/ubuntu.sources

RUN apt -y update && \
    apt -y install \
    make \
    which \
    wget \
    gcc \
    git \
    sqlite3 \
    libsqlite3-dev \
    python3 \
    python3-pip \
    ruby \
    ruby-dev \
    gnuplot \
    language-pack-ja \
    # feed作成用
    libxml2-dev

COPY --from=silex/emacs:31.1 /nix/store /nix/store
ENV PATH=/nix/store/emacs/bin:$PATH

COPY Gemfile* ./
RUN gem install bundler && bundle install

COPY requirements.txt ./
RUN pip3 install -r requirements.txt --break-system-packages

CMD /bin/sh

# build ================
FROM builder AS build

# MEMO: localeを日本にしないと、日本語ファイルが含まれるときにsqlite出力が失敗する
ENV LANG ja_JP.UTF-8
ENV LC_ALL ja_JP.UTF-8
ENV TZ Asia/Tokyo

# この環境変数でURLや相対パスを、本番用(GitHub Pages)かローカル用かを切り替える
ENV PRODUCTION true

WORKDIR /roam

COPY . /roam

RUN ./scripts/deploy.sh

CMD /bin/sh

# release ================
# GitHub Pages(production)
FROM gcr.io/distroless/static-debian11 AS release

COPY --from=build /roam/public /roam/public
COPY --from=build /roam/images /roam/public/images
COPY --from=build /roam/pdfs /roam/public/pdfs
COPY --from=builder /usr/bin/sleep /usr/bin/sleep

# Heroku(staging)
FROM ubuntu:26.04 AS staging

COPY --from=build /roam/public /roam/public

CMD cd /roam/public && python -m SimpleHTTPServer $PORT

# textlint ================
FROM node:26.13 AS textlint

WORKDIR /work

COPY package.json ./
COPY yarn.lock ./
RUN --mount=type=cache,target=/root/.npm \
    npm install

COPY .textlintrc ./
COPY prh.yml ./

# pandoc ================
FROM ubuntu:26.04 AS pandoc
ENV DEBIAN_FRONTEND=noninteractive

ARG UBUNTU_MIRROR=http://azure.archive.ubuntu.com/ubuntu/
RUN sed -i "s|http://archive.ubuntu.com/ubuntu/|${UBUNTU_MIRROR}|; s|http://security.ubuntu.com/ubuntu/|${UBUNTU_MIRROR}|" /etc/apt/sources.list.d/ubuntu.sources

RUN apt update && \
    apt install \
    -y \
    pandoc \
    texlive-lang-japanese \
    texlive-latex-extra \
    texlive-luatex \
    librsvg2-bin \
    pdftk \
    language-pack-ja
