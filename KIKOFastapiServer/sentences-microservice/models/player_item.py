from sqlalchemy import Column, ForeignKey, Index, Integer, String
from sqlalchemy.orm import relationship

from database import Base


class PlayerItem(Base):
    """Zdanie dodane do Playera. Trzyma tylko odnośnik, więc po edycji zdania Player ma nową treść."""

    __tablename__ = "player_items"

    id = Column(Integer, primary_key=True)
    user_id = Column(String, nullable=False)
    # unique: to samo zdanie jest na liście najwyżej raz (każde zdanie ma jednego właściciela)
    sentence_id = Column(Integer, ForeignKey("sentences.id", ondelete="CASCADE"), unique=True, nullable=False)
    position = Column(Integer, nullable=False)  # mniejsza = wyżej

    sentence = relationship("Sentence", back_populates="player_item")

    __table_args__ = (Index("ix_player_items_user_position", "user_id", "position"),)
