-- ══════════ LIFE TRACKER: SOCIAL SYSTEM ══════════
-- Run this SQL in Supabase SQL Editor

-- 1. User profiles (public info)
CREATE TABLE IF NOT EXISTS user_profiles (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT NOT NULL DEFAULT '',
  user_tag TEXT UNIQUE NOT NULL,
  avatar_emoji TEXT DEFAULT '👤',
  bio TEXT DEFAULT '',
  achievements_public BOOLEAN DEFAULT true,
  stats_public BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- 2. Friendships
CREATE TABLE IF NOT EXISTS friendships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected')),
  created_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(requester_id, receiver_id)
);

-- 3. Teams
CREATE TABLE IF NOT EXISTS teams (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_tag TEXT UNIQUE NOT NULL,
  name TEXT NOT NULL,
  description TEXT DEFAULT '',
  avatar_emoji TEXT DEFAULT '⚡',
  owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  max_members INT DEFAULT 20,
  is_public BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- 4. Team members
CREATE TABLE IF NOT EXISTS team_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),
  joined_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(team_id, user_id)
);

-- 5. Team challenges
CREATE TABLE IF NOT EXISTS team_challenges (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
  created_by UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT DEFAULT '',
  type TEXT NOT NULL CHECK (type IN ('study_hours', 'fasts', 'workouts', 'streak')),
  target_value NUMERIC NOT NULL,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- 6. Challenge progress
CREATE TABLE IF NOT EXISTS challenge_progress (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  challenge_id UUID NOT NULL REFERENCES team_challenges(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  current_value NUMERIC DEFAULT 0,
  completed BOOLEAN DEFAULT false,
  updated_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(challenge_id, user_id)
);

-- 7. Team join requests
CREATE TABLE IF NOT EXISTS team_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id UUID NOT NULL REFERENCES teams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected')),
  created_at TIMESTAMPTZ DEFAULT now(),
  UNIQUE(team_id, user_id)
);

-- ══════════ ROW LEVEL SECURITY ══════════

ALTER TABLE user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE friendships ENABLE ROW LEVEL SECURITY;
ALTER TABLE teams ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_challenges ENABLE ROW LEVEL SECURITY;
ALTER TABLE challenge_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE team_requests ENABLE ROW LEVEL SECURITY;

-- User profiles: anyone can read, only owner can update
CREATE POLICY "Profiles are viewable by everyone" ON user_profiles FOR SELECT USING (true);
CREATE POLICY "Users can insert own profile" ON user_profiles FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update own profile" ON user_profiles FOR UPDATE USING (auth.uid() = user_id);

-- Friendships: involved users can see
CREATE POLICY "Users can see own friendships" ON friendships FOR SELECT USING (auth.uid() = requester_id OR auth.uid() = receiver_id);
CREATE POLICY "Users can send friend requests" ON friendships FOR INSERT WITH CHECK (auth.uid() = requester_id);
CREATE POLICY "Users can update received requests" ON friendships FOR UPDATE USING (auth.uid() = receiver_id OR auth.uid() = requester_id);
CREATE POLICY "Users can delete own friendships" ON friendships FOR DELETE USING (auth.uid() = requester_id OR auth.uid() = receiver_id);

-- Teams: public teams visible to all, private only to members
CREATE POLICY "Public teams are viewable" ON teams FOR SELECT USING (is_public = true OR id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Users can create teams" ON teams FOR INSERT WITH CHECK (auth.uid() = owner_id);
CREATE POLICY "Owners can update teams" ON teams FOR UPDATE USING (auth.uid() = owner_id);
CREATE POLICY "Owners can delete teams" ON teams FOR DELETE USING (auth.uid() = owner_id);

-- Team members: visible to team members
CREATE POLICY "Team members are viewable by team" ON team_members FOR SELECT USING (team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()) OR team_id IN (SELECT id FROM teams WHERE is_public = true));
CREATE POLICY "Team management" ON team_members FOR INSERT WITH CHECK (auth.uid() = user_id OR team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));
CREATE POLICY "Leave team or admin remove" ON team_members FOR DELETE USING (auth.uid() = user_id OR team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));

-- Team challenges: viewable by team members
CREATE POLICY "Challenges viewable by team" ON team_challenges FOR SELECT USING (team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Members can create challenges" ON team_challenges FOR INSERT WITH CHECK (auth.uid() = created_by AND team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid()));
CREATE POLICY "Creator can update challenge" ON team_challenges FOR UPDATE USING (auth.uid() = created_by);
CREATE POLICY "Creator can delete challenge" ON team_challenges FOR DELETE USING (auth.uid() = created_by);

-- Challenge progress: viewable by team, updatable by self
CREATE POLICY "Progress viewable by team" ON challenge_progress FOR SELECT USING (challenge_id IN (SELECT id FROM team_challenges WHERE team_id IN (SELECT team_id FROM team_members WHERE user_id = auth.uid())));
CREATE POLICY "Users update own progress" ON challenge_progress FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users can update own progress" ON challenge_progress FOR UPDATE USING (auth.uid() = user_id);

-- Team requests: visible to team owner and requester
CREATE POLICY "Requests visible to involved" ON team_requests FOR SELECT USING (auth.uid() = user_id OR team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));
CREATE POLICY "Users can request to join" ON team_requests FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Owner can manage requests" ON team_requests FOR UPDATE USING (team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));
CREATE POLICY "Can delete own request" ON team_requests FOR DELETE USING (auth.uid() = user_id OR team_id IN (SELECT id FROM teams WHERE owner_id = auth.uid()));

-- ══════════ HELPER FUNCTION ══════════
-- Generate unique user tag
CREATE OR REPLACE FUNCTION generate_user_tag() RETURNS TEXT AS $$
DECLARE
  new_tag TEXT;
  tag_exists BOOLEAN;
BEGIN
  LOOP
    new_tag := 'LT-' || LPAD(FLOOR(RANDOM() * 10000)::TEXT, 4, '0');
    SELECT EXISTS(SELECT 1 FROM user_profiles WHERE user_tag = new_tag) INTO tag_exists;
    EXIT WHEN NOT tag_exists;
  END LOOP;
  RETURN new_tag;
END;
$$ LANGUAGE plpgsql;

-- Generate unique team tag
CREATE OR REPLACE FUNCTION generate_team_tag() RETURNS TEXT AS $$
DECLARE
  new_tag TEXT;
  tag_exists BOOLEAN;
BEGIN
  LOOP
    new_tag := 'EQ-' || LPAD(FLOOR(RANDOM() * 10000)::TEXT, 4, '0');
    SELECT EXISTS(SELECT 1 FROM teams WHERE team_tag = new_tag) INTO tag_exists;
    EXIT WHEN NOT tag_exists;
  END LOOP;
  RETURN new_tag;
END;
$$ LANGUAGE plpgsql;

-- ══════════ TEAM ACTIVITY FEED (MURAL) ══════════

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
