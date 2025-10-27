CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TYPE user_role AS ENUM (
    'guest',
    'member', 
    'board_member',
    'treasurer',
    'co_secretary',
    'secretary',
    'co_president',
    'president',
    'supervisor'
);

CREATE TYPE event_type AS ENUM ('workshop', 'session', 'seminar', 'program', 'competition', 'bootcamp');
CREATE TYPE event_mode AS ENUM ('physical', 'digital', 'hybrid');
CREATE TYPE project_status AS ENUM ('submitted', 'pending', 'approved', 'rejected');

CREATE TABLE users (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    email text NOT NULL,
    username text NOT NULL,
    displayName text,
    emailVerified boolean DEFAULT false,
    createdAt timestamp with time zone DEFAULT now(),
    updatedAt timestamp with time zone DEFAULT now(),
    avatar text,
    lastActiveAt timestamp with time zone DEFAULT now(),
    password_hash text NOT NULL,
    emailVerificationToken text,
    passwordResetToken text,
    passwordResetExpires timestamp with time zone,
    role user_role DEFAULT 'guest',
    bio text,
    skills text[] DEFAULT '{}',
    badges text[] DEFAULT '{}',
    CONSTRAINT users_pkey PRIMARY KEY (id),
    CONSTRAINT users_email_unique UNIQUE (email),
    CONSTRAINT users_username_unique UNIQUE (username)
);

ALTER TABLE users ENABLE ROW LEVEL SECURITY;

CREATE POLICY "users_select_policy" ON users FOR SELECT USING (id = current_setting('app.current_user_id', true));
CREATE POLICY "users_insert_policy" ON users FOR INSERT WITH CHECK (true);
CREATE POLICY "users_update_policy" ON users FOR UPDATE USING (id = current_setting('app.current_user_id', true));
CREATE POLICY "users_delete_policy" ON users FOR DELETE USING (id = current_setting('app.current_user_id', true));

CREATE INDEX idx_users_email ON users (email);
CREATE INDEX idx_users_username ON users (username);
CREATE INDEX idx_users_emailVerified ON users (emailVerified);
CREATE INDEX idx_users_createdAt ON users (createdAt);
CREATE INDEX idx_users_role ON users (role);

CREATE TABLE events (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    title text NOT NULL,
    description text,
    event_type event_type NOT NULL,
    event_mode event_mode NOT NULL,
    start_date timestamp with time zone NOT NULL,
    end_date timestamp with time zone,
    location text,
    virtual_link text,
    max_participants integer,
    min_role_required user_role DEFAULT 'guest',
    created_by text NOT NULL REFERENCES users(id),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    is_active boolean DEFAULT true,
    banner_image text,
    tags text[] DEFAULT '{}',
    CONSTRAINT events_pkey PRIMARY KEY (id)
);

CREATE TABLE event_registrations (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    event_id text NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    user_id text NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    registered_at timestamp with time zone DEFAULT now(),
    status text DEFAULT 'registered' CHECK (status IN ('registered', 'attended', 'cancelled')),
    CONSTRAINT event_registrations_pkey PRIMARY KEY (id),
    CONSTRAINT event_registrations_unique UNIQUE (event_id, user_id)
);

CREATE TABLE projects (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    title text NOT NULL,
    description text,
    deployed_url text,
    code_url text,
    screenshots text[] DEFAULT '{}',
    status project_status DEFAULT 'submitted',
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    approved_at timestamp with time zone,
    approved_by text REFERENCES users(id),
    tags text[] DEFAULT '{}',
    creators text[] DEFAULT '{}',
    creator_roles jsonb DEFAULT '{}',
    lead_creator text REFERENCES users(id),
    CONSTRAINT projects_pkey PRIMARY KEY (id)
);

CREATE TABLE resources (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    title text NOT NULL,
    description text,
    resource_type text NOT NULL CHECK (resource_type IN ('guide', 'cheat_sheet', 'tool', 'template', 'pdf', 'video', 'github_repo')),
    url text NOT NULL,
    thumbnail text,
    tags text[] DEFAULT '{}',
    is_nepali_focused boolean DEFAULT false,
    difficulty_level text DEFAULT 'beginner' CHECK (difficulty_level IN ('beginner', 'intermediate', 'advanced')),
    created_by text NOT NULL REFERENCES users(id),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    is_active boolean DEFAULT true,
    download_count integer DEFAULT 0,
    CONSTRAINT resources_pkey PRIMARY KEY (id)
);

CREATE TABLE wall_of_fame (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    title text NOT NULL,
    description text NOT NULL,
    photo text,
    achievement_date timestamp with time zone DEFAULT now(),
    user_id text REFERENCES users(id),
    created_by text NOT NULL REFERENCES users(id),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    is_featured boolean DEFAULT false,
    tags text[] DEFAULT '{}',
    CONSTRAINT wall_of_fame_pkey PRIMARY KEY (id)
);

CREATE TABLE badges (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    name text NOT NULL,
    description text,
    photo TEXT,
    banner TEXT,
    criteria text,
    is_active boolean DEFAULT true,
    CONSTRAINT badges_pkey PRIMARY KEY (id),
    CONSTRAINT badges_name_unique UNIQUE (name)
);

CREATE TABLE blogs (
    id text NOT NULL DEFAULT uuid_generate_v4(),
    title text NOT NULL,
    description text,
    slug text NOT NULL,
    content text NOT NULL,
    content_type text DEFAULT 'html' CHECK (content_type IN ('html', 'blocknote')),
    is_published boolean DEFAULT false,
    created_by text NOT NULL REFERENCES users(id),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    published_at timestamp with time zone,
    featured_image text,
    tags text[] DEFAULT '{}',
    CONSTRAINT blogs_pkey PRIMARY KEY (id),
    CONSTRAINT blogs_slug_unique UNIQUE (slug)
);

CREATE INDEX idx_events_start_date ON events (start_date);
CREATE INDEX idx_events_event_type ON events (event_type);
CREATE INDEX idx_events_min_role_required ON events (min_role_required);
CREATE INDEX idx_events_created_by ON events (created_by);
CREATE INDEX idx_events_is_active ON events (is_active);

CREATE INDEX idx_event_registrations_event_id ON event_registrations (event_id);
CREATE INDEX idx_event_registrations_user_id ON event_registrations (user_id);
CREATE INDEX idx_event_registrations_status ON event_registrations (status);

CREATE INDEX idx_projects_status ON projects (status);
CREATE INDEX idx_projects_created_at ON projects (created_at);
CREATE INDEX idx_projects_approved_by ON projects (approved_by);
CREATE INDEX idx_projects_lead_creator ON projects (lead_creator);
CREATE INDEX idx_projects_creators ON projects USING GIN (creators);

CREATE INDEX idx_resources_resource_type ON resources (resource_type);
CREATE INDEX idx_resources_created_by ON resources (created_by);
CREATE INDEX idx_resources_is_active ON resources (is_active);
CREATE INDEX idx_resources_difficulty_level ON resources (difficulty_level);

CREATE INDEX idx_wall_of_fame_user_id ON wall_of_fame (user_id);
CREATE INDEX idx_wall_of_fame_created_by ON wall_of_fame (created_by);
CREATE INDEX idx_wall_of_fame_is_featured ON wall_of_fame (is_featured);

CREATE INDEX idx_badges_name ON badges (name);
CREATE INDEX idx_badges_is_active ON badges (is_active);
CREATE INDEX idx_badges_created_by ON badges (created_by);

CREATE INDEX idx_blogs_slug ON blogs (slug);
CREATE INDEX idx_blogs_is_published ON blogs (is_published);
CREATE INDEX idx_blogs_created_by ON blogs (created_by);
CREATE INDEX idx_blogs_created_at ON blogs (created_at);
CREATE INDEX idx_blogs_published_at ON blogs (published_at);
CREATE INDEX idx_blogs_tags ON blogs USING GIN (tags);

ALTER TABLE events ENABLE ROW LEVEL SECURITY;
ALTER TABLE event_registrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE wall_of_fame ENABLE ROW LEVEL SECURITY;
ALTER TABLE badges ENABLE ROW LEVEL SECURITY;
ALTER TABLE blogs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "events_select_policy" ON events FOR SELECT USING (true);
CREATE POLICY "events_insert_policy" ON events FOR INSERT WITH CHECK (created_by = current_setting('app.current_user_id', true));
CREATE POLICY "events_update_policy" ON events FOR UPDATE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president'))
);
CREATE POLICY "events_delete_policy" ON events FOR DELETE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president'))
);

CREATE POLICY "event_registrations_select_policy" ON event_registrations FOR SELECT USING (
    user_id = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM events e WHERE e.id = event_id AND e.created_by = current_setting('app.current_user_id', true)) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president', 'secretary', 'co_secretary'))
);
CREATE POLICY "event_registrations_insert_policy" ON event_registrations FOR INSERT WITH CHECK (user_id = current_setting('app.current_user_id', true));
CREATE POLICY "event_registrations_update_policy" ON event_registrations FOR UPDATE USING (user_id = current_setting('app.current_user_id', true));
CREATE POLICY "event_registrations_delete_policy" ON event_registrations FOR DELETE USING (user_id = current_setting('app.current_user_id', true));

CREATE POLICY "projects_select_policy" ON projects FOR SELECT USING (true);
CREATE POLICY "projects_insert_policy" ON projects FOR INSERT WITH CHECK (
    lead_creator = current_setting('app.current_user_id', true) OR
    current_setting('app.current_user_id', true) = ANY(creators)
);
CREATE POLICY "projects_update_policy" ON projects FOR UPDATE USING (
    lead_creator = current_setting('app.current_user_id', true) OR
    current_setting('app.current_user_id', true) = ANY(creators) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president', 'secretary', 'co_secretary'))
);
CREATE POLICY "projects_delete_policy" ON projects FOR DELETE USING (
    lead_creator = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president'))
);

CREATE POLICY "resources_select_policy" ON resources FOR SELECT USING (is_active = true OR created_by = current_setting('app.current_user_id', true));
CREATE POLICY "resources_insert_policy" ON resources FOR INSERT WITH CHECK (created_by = current_setting('app.current_user_id', true));
CREATE POLICY "resources_update_policy" ON resources FOR UPDATE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president', 'secretary', 'co_secretary'))
);
CREATE POLICY "resources_delete_policy" ON resources FOR DELETE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president'))
);

CREATE POLICY "wall_of_fame_select_policy" ON wall_of_fame FOR SELECT USING (true);
CREATE POLICY "wall_of_fame_insert_policy" ON wall_of_fame FOR INSERT WITH CHECK (created_by = current_setting('app.current_user_id', true));
CREATE POLICY "wall_of_fame_update_policy" ON wall_of_fame FOR UPDATE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president', 'secretary', 'co_secretary'))
);
CREATE POLICY "wall_of_fame_delete_policy" ON wall_of_fame FOR DELETE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president'))
);

CREATE POLICY "badges_select_policy" ON badges FOR SELECT USING (is_active = true);
CREATE POLICY "badges_insert_policy" ON badges FOR INSERT WITH CHECK (
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president'))
);
CREATE POLICY "badges_update_policy" ON badges FOR UPDATE USING (
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president'))
);
CREATE POLICY "badges_delete_policy" ON badges FOR DELETE USING (
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president'))
);

CREATE POLICY "blogs_select_policy" ON blogs FOR SELECT USING (is_published = true OR created_by = current_setting('app.current_user_id', true));
CREATE POLICY "blogs_insert_policy" ON blogs FOR INSERT WITH CHECK (created_by = current_setting('app.current_user_id', true));
CREATE POLICY "blogs_update_policy" ON blogs FOR UPDATE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president', 'co_president', 'secretary', 'co_secretary'))
);
CREATE POLICY "blogs_delete_policy" ON blogs FOR DELETE USING (
    created_by = current_setting('app.current_user_id', true) OR
    EXISTS (SELECT 1 FROM users WHERE id = current_setting('app.current_user_id', true) AND role IN ('supervisor', 'president'))
);