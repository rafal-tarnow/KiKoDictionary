"""Add player_settings (tempo, przerwa i powtarzanie w Playerze)

Nowa, pusta tabela; bez wiersza użytkownik ma ustawienia domyślne.

Revision ID: a9d4c7e1b5f2
Revises: e5f9c2b7a3d8
Create Date: 2026-12-30 21:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'a9d4c7e1b5f2'
down_revision: Union[str, Sequence[str], None] = 'e5f9c2b7a3d8'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    op.create_table(
        'player_settings',
        sa.Column('user_id', sa.String(), nullable=False),
        sa.Column('speed_percent', sa.Integer(), nullable=False),
        sa.Column('pause_seconds', sa.Integer(), nullable=False),
        sa.Column('repeat', sa.String(length=3), nullable=False),
        sa.PrimaryKeyConstraint('user_id'),
    )


def downgrade() -> None:
    """Downgrade schema."""
    op.drop_table('player_settings')
