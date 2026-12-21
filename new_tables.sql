-- ══════════ NOVAS TABELAS: Mural, Agenda, Treinos Compartilhados ══════════
-- Cole e execute no Supabase SQL Editor

CREATE TABLE IF NOT EXISTS team_activities (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('workout', 'study', 'fast', 'challenge', 'streak')),
  data JSONB DEFAULT '{}',
  created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS team_agenda (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  event_date DATE NOT NULL,
  event_time TIME,
  created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS team_shared_workouts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT DEFAULT '',
  exercises JSONB DEFAULT '[]',
  created_at TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE team_activities ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_agenda ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_shared_workouts ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Activities viewable by team" ON team_activities FOR SELECT USING (team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Members can post activities" ON team_activities FOR INSERT WITH CHECK (auth.uid() = user_id AND team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Users can delete own activities" ON team_activities FOR DELETE USING (auth.uid() = user_id);

CREATE POLICY "Agenda viewable by team" ON team_agenda FOR SELECT USING (team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Members can create events" ON team_agenda FOR INSERT WITH CHECK (auth.uid() = created_by AND team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Creator or owner can delete events" ON team_agenda FOR DELETE USING (auth.uid() = created_by OR team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));

CREATE POLICY "Shared workouts viewable by team" ON team_shared_workouts FOR SELECT USING (team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Members can create shared workouts" ON team_shared_workouts FOR INSERT WITH CHECK (auth.uid() = created_by AND team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Creator or owner can delete shared workouts" ON team_shared_workouts FOR DELETE USING (auth.uid() = created_by OR team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));
CREATE POLICY "Creator can update shared workouts" ON team_shared_workouts FOR UPDATE USING (auth.uid() = created_by);

CREATE INDEX IF NOT EXISTS idx_team_activities_team_date ON team_activities(team_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_team_agenda_team_date ON team_agenda(team_id, event_date);
CREATE INDEX IF NOT EXISTS idx_team_shared_workouts_team ON team_shared_workouts(team_id);
