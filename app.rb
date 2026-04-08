require 'sinatra'
require 'sinatra/activerecord'
require 'sqlite3'
require 'json'

set :database, {adapter: "sqlite3", database: "football_manager.sqlite3"}

# --- Database Model ---
class Player < ActiveRecord::Base
  def total_skill
    (defensive || 0) + (midfield || 0) + (forward || 0)
  end
end

# Ensure table exists
if !ActiveRecord::Base.connection.table_exists?(:players)
  ActiveRecord::Base.connection.create_table :players do |t|
    t.string :name
    t.integer :defensive
    t.integer :midfield
    t.integer :forward
    t.integer :stamina
    t.integer :consistency, default: 5
  end
end

# --- Engine Logic ---
helpers do
  def get_performance(player, role)
    base = case role
           when :def then player.defensive
           when :mid then player.midfield
           when :fwd then player.forward
           else player.total_skill / 3.0
           end
    
    # 1-10 consistency: 10 = 5% variance, 1 = 50% variance
    variance = (11 - (player.consistency || 5)) * 0.05
    chaos = rand((1.0 - variance)..(1.0 + variance))
    
    (base * (player.stamina / 100.0) * chaos).round(2)
  end
end

# --- Routes ---

get '/' do
  @players = Player.order(name: :asc)
  erb :index
end

post '/update_player/:id' do
  player = Player.find(params[:id])
  if player.update(params[:field] => params[:value])
    content_type :json
    { success: true, new_total: player.total_skill }.to_json
  else
    status 400
  end
end

post '/add_player' do
  Player.create(params[:player])
  redirect '/'
end

post '/delete_player/:id' do
  Player.find(params[:id]).destroy
  redirect '/'
end

get '/generate' do
  @pool = Player.all.to_a
  if @pool.size < 10
    return "You need at least 10 players! Current count: #{@pool.size}. <a href='/'>Go back</a>"
  end

  @teams = [
    { name: "Team A", slots: {}, total: 0 },
    { name: "Team B", slots: {}, total: 0 }
  ]

  # Snake Draft Sequence
  sequence = [
    [:fwd, 0], [:fwd, 1], [:def, 1], [:def, 0], 
    [:mid, 0], [:mid, 1], [:mid, 1], [:mid, 0], 
    [:flex, 0], [:flex, 1]
  ]

  sequence.each do |role, t_idx|
    best_p = @pool.max_by { |p| get_performance(p, role) }
    score = get_performance(best_p, role)
    
    slot_key = (role == :mid && @teams[t_idx][:slots].key?(:mid1)) ? :mid2 : (role == :mid ? :mid1 : role)
    
    @teams[t_idx][:slots][slot_key] = { name: best_p.name, score: score }
    @teams[t_idx][:total] += score
    @pool.delete(best_p)
  end

  erb :result
end

__END__

@@layout
<!DOCTYPE html>
<html>
<head>
  <title>Ruby FM 11.0</title>
  <style>
    body { font-family: 'Segoe UI', sans-serif; margin: 40px; background: #1a1a1a; color: #eee; }
    .container { background: #2d2d2d; padding: 30px; border-radius: 12px; max-width: 1000px; margin: auto; }
    table { width: 100%; border-collapse: collapse; margin: 25px 0; background: #333; }
    th, td { padding: 12px; border-bottom: 1px solid #444; text-align: center; }
    th { background: #444; color: #00ff88; }
    .inline-edit { background: transparent; border: 1px solid transparent; color: #00ff88; text-align: center; width: 45px; font-size: 1em; border-radius: 4px; }
    .inline-edit:hover { border-color: #555; background: #444; }
    .btn { background: #00ff88; color: #1a1a1a; padding: 10px 20px; text-decoration: none; border-radius: 6px; font-weight: bold; border: none; cursor: pointer; display: inline-block; }
    .btn-del { background: #ff4444; color: white; padding: 5px 10px; font-size: 0.8em; }
    .team-box { display: inline-block; width: 46%; vertical-align: top; background: #383838; padding: 15px; border-radius: 8px; border: 1px solid #00ff8833; }
    .total-col { color: #888; font-weight: bold; }
  </style>
</head>
<body>
  <div class="container">
    <%= yield %>
  </div>
  <script>
    function updatePlayer(id, field, value) {
      const formData = new FormData();
      formData.append('field', field);
      formData.append('value', value);
      fetch(`/update_player/${id}`, { method: 'POST', body: formData })
      .then(r => r.json()).then(data => {
        if (data.success) document.getElementById(`total-${id}`).innerText = data.new_total;
      });
    }
  </script>
</body>
</html>

@@index
<h1>Squad Roster</h1>
<form action="/add_player" method="post" style="display: flex; gap: 10px; background: #383838; padding: 20px; border-radius: 8px;">
  <input type="text" name="player[name]" placeholder="New Player Name" required style="background:#444; color:white; border:1px solid #555; padding:8px; border-radius:4px; flex-grow: 1;">
  <button type="submit" class="btn">Add Player</button>
</form>

<table>
  <tr><th>Name</th><th>Def</th><th>Mid</th><th>Fwd</th><th>Sum</th><th>Cons</th><th>Stam%</th><th>Action</th></tr>
  <% @players.each do |p| %>
    <tr>
      <td><%= p.name %></td>
      <td><input type="number" class="inline-edit" value="<%= p.defensive %>" onchange="updatePlayer(<%= p.id %>, 'defensive', this.value)"></td>
      <td><input type="number" class="inline-edit" value="<%= p.midfield %>" onchange="updatePlayer(<%= p.id %>, 'midfield', this.value)"></td>
      <td><input type="number" class="inline-edit" value="<%= p.forward %>" onchange="updatePlayer(<%= p.id %>, 'forward', this.value)"></td>
      <td class="total-col" id="total-<%= p.id %>"><%= p.total_skill %></td>
      <td><input type="number" class="inline-edit" value="<%= p.consistency %>" onchange="updatePlayer(<%= p.id %>, 'consistency', this.value)"></td>
      <td><input type="number" class="inline-edit" value="<%= p.stamina %>" style="width:60px" onchange="updatePlayer(<%= p.id %>, 'stamina', this.value)"></td>
      <td>
        <form action="/delete_player/<%= p.id %>" method="post" style="display:inline;">
          <button type="submit" class="btn btn-del" onclick="return confirm('Delete?')">×</button>
        </form>
      </td>
    </tr>
  <% end %>
</table>
<div style="text-align: center;"><a href="/generate" class="btn" style="background: #00a2ff;">Generate Match Teams</a></div>

@@result
<h1>Match Lineups</h1>
<div style="display: flex; justify-content: space-between;">
  <% @teams.each do |team| %>
    <div class="team-box">
      <h2><%= team[:name] %> <small style="color:#888; font-size:0.6em;">Power: <%= team[:total].round(2) %></small></h2>
      <ul style="list-style: none; padding: 0;">
        <% team[:slots].each do |role, data| %>
          <li style="margin-bottom: 12px; border-bottom: 1px solid #444; padding-bottom: 4px;">
            <span style="color: #00ff88; font-size: 0.7em; text-transform: uppercase;"><%= role %></span><br>
            <strong><%= data[:name] %></strong> 
            <span style="float: right; color: #888;">Eff: <%= data[:score] %></span>
          </li>
        <% end %>
      </ul>
    </div>
  <% end %>
</div>
<div style="text-align: center; margin-top: 30px;">
  <a href="/generate" class="btn" style="background: #ffaa00; color: #1a1a1a;">Reroll Chaos</a>
  <a href="/" class="btn">Back to Roster</a>
</div>
