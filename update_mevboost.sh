#!/bin/bash

# Author: coincashew.eth | coincashew.com
# License: GNU GPL
# Source: https://github.com/coincashew/ethpillar
# Description: EthPillar is a one-liner setup tool and node management TUI
#
# Made for home and solo stakers 🏠🥩

BASE_DIR=$HOME/git/ethpillar

# Load functions
# shellcheck disable=SC1091
source "$BASE_DIR"/functions.sh

# Get machine info
_platform=$(get_platform)
_arch=$(get_arch)

MEVBOOST_API="https://api.github.com/repos/PBS-Foundation/mev-boost"
CHANGES_URL="https://github.com/PBS-Foundation/mev-boost/releases"

function getCurrentVersion(){
    VERSION=$(mev-boost --version 2>&1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n 1)
    if [[ -z "$VERSION" ]]; then
        VERSION="Client not installed or version unknown."
    fi
}

function selectCustomTag(){
	local _listTags _tag
	_listTags=$(curl -fsSL --max-time 15 "$MEVBOOST_API/tags" | jq -r '.[].name | strings' | sort -Vr)
	if [ -z "$_listTags" ]; then
		error "❌ Could not retrieve tags. Try again later."
	fi
	info "ℹ️  Select the Version: Type the number to use. For example, 2 (for the 2nd most recent release)"
	select _tag in $_listTags; do
        if [ -n "$_tag" ]; then
			__OTHERTAG=$_tag
            break
        else
            error "❌ Invalid input. Enter the line # corresponding to a tag."
        fi
    done
}

function promptYesNo(){
	# Remove front v if present
	if [[ "${VERSION#v}" == "${TAG#v}" ]]; then
		whiptail --title "Already updated" --msgbox "You are already on the latest version: ${VERSION#v}" 10 78
	    if whiptail --title "Different Version of mevboost" --defaultno --yesno "Would you like to install a different version?" 8 78; then
			selectCustomTag
			updateClient "$__OTHERTAG"
			promptViewLogs
		fi
		return
	fi
    __MSG="Installed Version is: ${VERSION#v}\nLatest Version is:    ${TAG#v}\n\nReminder: Always read the release notes for breaking changes: $CHANGES_URL\n\nDo you want to update mevboost to ${TAG#v}?"
	__SELECTTAG=$(whiptail --title "🔧 Update mevboost" --menu \
	      "$__MSG" 18 78 2 \
	      "LATEST" "| Installs ${TAG#v}, the latest release" \
	      "OTHER " "| I will select a different version" \
	      3>&1 1>&2 2>&3)
	if [ -z "$__SELECTTAG" ]; then exit; fi # pressed cancel
	if [[ $__SELECTTAG == "LATEST" ]]; then
		updateClient "$TAG"
		promptViewLogs
	else
		selectCustomTag
		updateClient "$__OTHERTAG"
		promptViewLogs
	fi
}

function promptViewLogs(){
    if whiptail --title "Update complete" --yesno "Would you like to view logs and confirm everything is running properly?" 8 78; then
		sudo bash -c 'journalctl -fu mevboost | ccze -A'
    fi
}

function getLatestVersion(){
	LATEST_RELEASE=$(curl -fsSL --max-time 15 "$MEVBOOST_API/releases/latest") \
		|| error "❌ Could not retrieve the latest MEV-Boost release."
	TAG=$(jq -er '.tag_name | strings | select(length > 0)' <<< "$LATEST_RELEASE") \
		|| error "❌ Could not determine the latest MEV-Boost version."
}

function updateClient(){
	local release="$LATEST_RELEASE"
	if [[ "$1" != "$TAG" ]]; then
		release=$(curl -fsSL --max-time 15 "$MEVBOOST_API/releases/tags/$1") \
			|| error "❌ Could not retrieve MEV-Boost release $1."
	fi
	BINARIES_URL=$(jq -er --arg suffix "_${_platform,,}_${_arch}.tar.gz" \
		'.assets[]? | select(.name | ascii_downcase | endswith($suffix)) | .browser_download_url | strings | select(length > 0)' <<< "$release") \
		|| error "❌ Could not determine download URL for ${_platform}_${_arch}."
	info "ℹ️  Downloading URL: $BINARIES_URL"
	cd "$HOME" || true
	# Download
	wget -O mev-boost.tar.gz "$BINARIES_URL" || error "❌ Failed to download mev-boost binary."
	# Untar
	tar -xzvf mev-boost.tar.gz -C "$HOME" || error "❌ Failed to extract mev-boost archive."
	# Cleanup
	rm mev-boost.tar.gz LICENSE README.md
	sudo systemctl stop mevboost
	sudo mv "$HOME"/mev-boost /usr/local/bin || error "❌ Failed to move mev-boost binary to /usr/local/bin."
	sudo systemctl start mevboost
}

getCurrentVersion
getLatestVersion
promptYesNo
