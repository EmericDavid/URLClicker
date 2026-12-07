# Test runner for URLClicker: Lua 5.1 (the WoW dialect), LuaRocks and busted, plus
# zip and unzip for the packaging script (scripts/package.sh) and its tests.
# Used locally (see README) and by the GitHub workflows, so both runs match.
FROM alpine:3.20

RUN apk add --no-cache lua5.1 luarocks5.1 zip unzip \
    && apk add --no-cache --virtual .build-deps build-base lua5.1-dev \
    && luarocks-5.1 install busted 2.2.0-1 \
    && apk del .build-deps

WORKDIR /addon
ENTRYPOINT ["busted"]
