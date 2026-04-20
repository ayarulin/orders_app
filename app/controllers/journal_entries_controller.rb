class JournalEntriesController < ApplicationController
  def index
    @entries = Journal::Entry
      .includes(:journal, account: :user)
      .order(id: :desc)
      .limit(500)
  end
end
